require "pg/errors"
require "pg/client"
require "pg/gem/constants"
require "pg/gem/errors"
require "pg/gem/type_map"

module PG
  # One command's result. Its rows are kept as pg/wire.rb decodes them: one
  # flat Array of text values and one of NULL flags.
  class Result
    include Constants
    include Enumerable

    STATUS_NAMES = {
      PGRES_EMPTY_QUERY => "PGRES_EMPTY_QUERY",
      PGRES_COMMAND_OK => "PGRES_COMMAND_OK",
      PGRES_TUPLES_OK => "PGRES_TUPLES_OK",
      PGRES_COPY_OUT => "PGRES_COPY_OUT",
      PGRES_COPY_IN => "PGRES_COPY_IN",
      PGRES_BAD_RESPONSE => "PGRES_BAD_RESPONSE",
      PGRES_NONFATAL_ERROR => "PGRES_NONFATAL_ERROR",
      PGRES_FATAL_ERROR => "PGRES_FATAL_ERROR",
      PGRES_COPY_BOTH => "PGRES_COPY_BOTH",
      PGRES_SINGLE_TUPLE => "PGRES_SINGLE_TUPLE",
    }.freeze

    # One column of a RowDescription.
    Field = Struct.new(:name, :table, :column, :type, :size, :mod, :format)

    def self.res_status(status)
      STATUS_NAMES.fetch(status, "invalid ExecStatusType code")
    end

    attr_reader :type_map

    def error_message
      live
      @error_message
    end
    alias result_error_message error_message

    # error: an ErrorMessage; nil unless the status is an error.
    def initialize(connection, status, error = nil)
      @connection = connection
      @result_status = status
      @error = error
      @error_message = error ? error.to_s : ""
      @fields = []
      @values = []
      @nulls = []
      @ntuples = 0
      @tag = ""
      @param_types = []
      @type_map = TypeMapAllStrings.new
      @decoders = []
      @cleared = false
    end

    # -- filled in by the connection ---------------------------------------

    attr_writer :param_types

    def set_fields(body)
      @fields = Result.decode_fields(body)
      @names = nil
      @binary = @fields.any? { |field| field.format == 1 }
    end

    # A CopyInResponse or CopyOutResponse: the format, then one per column.
    def copy_formats(body)
      formats = body.byteslice(1, body.bytesize - 1).unpack("n*").drop(1)
      @fields = formats.map { |format| Field.new("", 0, 0, 0, 0, 0, format) }
      @binary = body.getbyte(0) == 1
    end

    # The Arrays the parser appends values and NULL flags to.
    def storage
      [@values, @nulls]
    end

    def add_rows(count)
      @ntuples += count
    end

    def tag=(tag)
      @tag = tag
      @counter = nil
    end

    def self.decode_fields(body)
      pos = 2
      Array.new(body.unpack1("n")) do
        stop = body.index("\0", pos)
        name = body.byteslice(pos, stop - pos).force_encoding("UTF-8").freeze
        table, column, type, size, mod, format = body.byteslice(stop + 1, 18).unpack("Ns>Ns>l>n")
        pos = stop + 19
        Field.new(name, table, column, type, size, mod, format)
      end
    end

    # -- status -----------------------------------------------------------

    def result_status
      live
      @result_status
    end

    def res_status(status = result_status)
      Result.res_status(status)
    end

    def check
      raise UnableToSend.new(@connection.error_message, connection: @connection) if @cleared
      return self unless @error
      raise PG.error_class(error_field(PG_DIAG_SQLSTATE)).new(error_message, connection: @connection, result: self)
    end
    alias check_result check

    def error_field(code)
      live
      @error&.field(code)
    end
    alias result_error_field error_field

    def verbose_error_message(verbosity, context_visibility)
      live
      @error ? @error.text(verbosity, context_visibility) : ""
    end
    alias result_verbose_error_message verbose_error_message

    def clear
      @cleared = true
      @values = @nulls = @fields = []
      @names = nil
      nil
    end

    def cleared?
      @cleared
    end

    def autoclear?
      false
    end

    def cmd_status
      live
      @tag.dup
    end

    def cmd_tuples
      live
      (@counter ||= PgResult.new([], [], [], @tag, [])).cmd_tuples
    end
    alias cmdtuples cmd_tuples

    # The OID of a row inserted into a table WITH OIDS: none since 12.
    def oid_value
      live
      nil
    end

    # -- shape ------------------------------------------------------------

    def ntuples
      live
      @ntuples
    end
    alias num_tuples ntuples

    def nfields
      live
      @fields.length
    end
    alias num_fields nfields

    def fields
      live
      @names ||= @fields.map(&:name)
      @names.dup
    end

    def binary_tuples
      live
      @binary ? 1 : 0
    end

    def fname(column)
      field(column).name
    end

    def fnumber(name)
      raise TypeError, "wrong argument type #{name.class} (expected String)" unless name.is_a?(String)
      find_field(name) or raise ArgumentError, "Unknown field: #{name}"
    end

    def ftype(column)
      field(column).type
    end

    def fmod(column)
      field(column).mod
    end

    def fsize(column)
      field(column).size
    end

    def fformat(column)
      field(column).format
    end

    def ftable(column)
      field(column).table
    end

    def ftablecol(column)
      field(column).column
    end

    def nparams
      live
      @param_types.length
    end

    def paramtype(index)
      live
      @param_types.fetch(index) { raise ArgumentError, "invalid parameter number #{index}" }
    end

    # -- values -----------------------------------------------------------

    def type_map=(type_map)
      raise TypeError, "wrong argument type #{type_map.class} (expected PG::TypeMap)" unless type_map.is_a?(TypeMap)
      live
      @decoders = type_map.result_decoders(self)
      @type_map = type_map
    end

    def map_types!(type_map)
      self.type_map = type_map
      self
    end

    def getvalue(row, column)
      value(cell(row, column), row, column)
    end

    def getisnull(row, column)
      @nulls[cell(row, column)] == 1
    end

    def getlength(row, column)
      @values[cell(row, column)].bytesize
    end

    def values
      Array.new(ntuples) { |row| row_values(row) }
    end

    def tuple_values(row)
      raise IndexError, "Index #{row} is out of range" unless row.between?(0, ntuples - 1)
      row_values(row)
    end

    def column_values(column)
      raise IndexError, "no column #{column} in result" unless column.between?(0, nfields - 1)
      Array.new(ntuples) { |row| value(row * @fields.length + column, row, column) }
    end

    def field_values(name)
      raise TypeError, "wrong argument type #{name.class} (expected String or Symbol)" unless name.is_a?(String) || name.is_a?(Symbol)
      column = find_field(name.to_s) or raise IndexError, "no such field '#{name}' in result"
      column_values(column)
    end

    def [](row)
      raise IndexError, "Index #{row} is out of range" unless row.between?(0, ntuples - 1)
      fields.zip(row_values(row)).to_h
    end

    def each
      return enum_for(:each) { ntuples } unless block_given?
      ntuples.times { |row| yield self[row] }
      self
    end

    def each_row
      return enum_for(:each_row) { ntuples } unless block_given?
      ntuples.times { |row| yield row_values(row) }
      self
    end

    def inspect
      state = cleared? ? "cleared" : "status=#{res_status} ntuples=#{ntuples} nfields=#{nfields} cmd_tuples=#{cmd_tuples}"
      "#{to_s.delete_suffix(">")} #{state}>"
    end

    private

    def live
      raise Error.new("result has been cleared", connection: @connection) if @cleared
    end

    def field(column)
      live
      raise ArgumentError, "invalid field number #{column}" unless column.between?(0, @fields.length - 1)
      @fields[column]
    end

    # As PQfnumber: folded to lower case outside double quotes.
    def find_field(name)
      live
      folded = name.include?("\"") ? name.gsub(/"((?:[^"]|"")*)"|[^"]+/) { $1 ? $1.gsub("\"\"", "\"") : $&.downcase } : name.downcase
      @fields.index { |field| field.name == folded }
    end

    def cell(row, column)
      raise ArgumentError, "invalid tuple number #{row}" unless row.between?(0, ntuples - 1)
      raise ArgumentError, "invalid field number #{column}" unless column.between?(0, @fields.length - 1)
      row * @fields.length + column
    end

    def row_values(row)
      width = @fields.length
      base = row * width
      Array.new(width) { |column| value(base + column, row, column) }
    end

    # A String is a copy, so changing it can't change the result.
    def value(index, row, column)
      return if @nulls[index] == 1
      text = @values[index].dup
      text.force_encoding("BINARY") if @binary && @fields[column].format == 1
      decoder = @decoders[column]
      decoder ? decoder.decode(text, row, column) : text
    end
  end

  # The fields of an ErrorResponse or NoticeResponse, or an error of the
  # client's own, and the text libpq makes of them.
  class ErrorMessage
    include Constants

    # Columns of a long statement line shown around the error position.
    DISPLAY_SIZE = 60
    MIN_RIGHT_CUT = 10

    def self.from_client(message)
      new(PgErrorResult.new(""), message: message)
    end

    def initialize(fields, query: nil, fatal: true, verbosity: PQERRORS_DEFAULT, context: PQSHOW_CONTEXT_ERRORS, message: nil)
      @fields = fields
      @query = query
      @fatal = fatal
      @message = message || text(verbosity, context)
    end

    def field(code)
      @fields.error_field(code)
    end

    def to_s
      @message
    end

    def text(verbosity, context)
      return @message if field(PG_DIAG_SEVERITY).nil?
      out = +"#{field(PG_DIAG_SEVERITY)}:  "
      return out << "#{field(PG_DIAG_SQLSTATE)}\n" if verbosity == PQERRORS_SQLSTATE
      out << "#{field(PG_DIAG_SQLSTATE)}: " if verbosity == PQERRORS_VERBOSE
      out << field(PG_DIAG_MESSAGE_PRIMARY).to_s
      position, query = field(PG_DIAG_STATEMENT_POSITION), @query
      position, query = field(PG_DIAG_INTERNAL_POSITION), field(PG_DIAG_INTERNAL_QUERY) if position.nil?
      query = nil if verbosity == PQERRORS_TERSE
      out << " at character #{position}" if position && query.nil?
      out << "\n"
      return out if verbosity == PQERRORS_TERSE
      out << point_at(query, position.to_i) if position && query && position.to_i > 0
      line(out, "DETAIL", PG_DIAG_MESSAGE_DETAIL)
      line(out, "HINT", PG_DIAG_MESSAGE_HINT)
      line(out, "QUERY", PG_DIAG_INTERNAL_QUERY)
      line(out, "CONTEXT", PG_DIAG_CONTEXT) if context == PQSHOW_CONTEXT_ALWAYS || (context == PQSHOW_CONTEXT_ERRORS && @fatal)
      add_verbose(out) if verbosity == PQERRORS_VERBOSE
      out
    end

    private

    def line(out, label, code)
      value = field(code)
      out << "#{label}:  #{value}\n" if value
    end

    def add_verbose(out)
      line(out, "SCHEMA NAME", PG_DIAG_SCHEMA_NAME)
      line(out, "TABLE NAME", PG_DIAG_TABLE_NAME)
      line(out, "COLUMN NAME", PG_DIAG_COLUMN_NAME)
      line(out, "DATATYPE NAME", PG_DIAG_DATATYPE_NAME)
      line(out, "CONSTRAINT NAME", PG_DIAG_CONSTRAINT_NAME)
      function, file, number = field(PG_DIAG_SOURCE_FUNCTION), field(PG_DIAG_SOURCE_FILE), field(PG_DIAG_SOURCE_LINE)
      return unless function || file || number
      out << "LOCATION:  "
      out << "#{function}, " if function
      out << "#{file}:#{number}" if file && number
      out << "\n"
    end

    # The statement's line with the error and a caret below the position,
    # cut to DISPLAY_SIZE columns as libpq cuts it. A line ends at "\n", "\r"
    # or "\r\n".
    def point_at(query, position)
      before = query[0, position - 1] || query
      number = before.scan(/\r\n?|\n/).length + 1
      start = (before.rindex(/[\r\n]/) || -1) + 1
      stop = query.index(/[\r\n]/, before.length) || query.length
      chars = query[start, stop - start].tr("\t", " ").chars
      # The column each character starts at, then the line's width.
      columns = [0]
      chars.each { |c| columns << columns.last + (wide?(c) ? 2 : 1) }
      at = before.length - start
      from, to = 0, chars.length
      if columns[to] > DISPLAY_SIZE
        if DISPLAY_SIZE >= columns[at] + MIN_RIGHT_CUT
          to -= 1 while columns[to] > DISPLAY_SIZE
        else
          to -= 1 while columns[to] - columns[at] > MIN_RIGHT_CUT
          from += 1 while columns[to] - columns[from] > DISPLAY_SIZE
        end
      end
      head = "LINE #{number}: #{"..." if from > 0}"
      tail = "..." if to < chars.length
      "#{head}#{chars[from...to].join}#{tail}\n#{" " * (head.length + columns[at] - columns[from])}^\n"
    end

    def wide?(char)
      code = char.ord
      code >= 0x1100 && (code <= 0x115f || code.between?(0x2e80, 0xa4cf) || code.between?(0xac00, 0xd7a3) ||
        code.between?(0xf900, 0xfaff) || code.between?(0xfe30, 0xfe6f) || code.between?(0xff00, 0xff60) ||
        code.between?(0xffe0, 0xffe6) || code.between?(0x1f300, 0x1f64f) || code.between?(0x1f900, 0x1f9ff) || code.between?(0x20000, 0x3fffd))
    end
  end
end
