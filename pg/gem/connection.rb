require "socket"
require "securerandom"
require "pg/wire"
require "pg/gem/scram"
require "pg/conninfo"
require "pg/gem/constants"
require "pg/gem/errors"
require "pg/gem/escape"
require "pg/gem/result"
require "pg/gem/type_map"

module PG
  # The pg gem's connection. A command goes out in one write and its
  # results come one at a time from get_result, as libpq's asynchronous
  # calls work; exec and its kin are made of those. Every wait is on the
  # Ruby socket, so other threads and fibers run meanwhile.
  class Connection
    include Constants

    LOST = "server closed the connection unexpectedly\n" \
      "\tThis probably means the server terminated abnormally\n" \
      "\tbefore or while processing the request.\n"
    private_constant :LOST

    # conndefaults' values for settings no variable sets.
    COMPILED = {
      "port" => "5432", "channel_binding" => "prefer", "sslmode" => "prefer", "sslnegotiation" => "postgres",
      "sslcertmode" => "allow", "gssencmode" => "prefer", "target_session_attrs" => "any", "load_balance_hosts" => "disable",
    }.freeze
    private_constant :COMPILED

    KEPT = %w[host hostaddr port dbname options].freeze
    private_constant :KEPT

    class << self
      # Spinel loses the result's type when this yields instead.
      def new(*args, **settings, &block)
        conn = allocate
        conn.send(:initialize, *args, **settings)
        return conn if block.nil?
        begin
          block.call(conn)
        ensure
          conn.finish
        end
      end
      alias connect new
      alias open new

      def conndefaults
        info = PgConnInfo.new
        PgConnInfo::KEYWORDS.each_slice(2).map do |keyword, variable|
          entry = { keyword: keyword }
          entry[:envvar] = variable unless variable == "-"
          entry[:compiled] = COMPILED[keyword] if COMPILED.key?(keyword)
          value = info.setting(keyword)
          value = COMPILED[keyword] if value == ""
          value = info.user if keyword == "user"
          entry[:val] = value.dup if value
          entry
        end
      end

      def conndefaults_hash
        conndefaults.to_h { |entry| [entry[:keyword].to_sym, entry[:val]] }
      end

      def conninfo_parse(string)
        info = PgConnInfo.parse(string)
        PgConnInfo::KEYWORDS.each_slice(2).map do |keyword, _|
          entry = { keyword: keyword }
          entry[:val] = info[keyword] if info[keyword]
          entry
        end
      rescue ConnectionBad => e
        raise Error, "#{e.message.delete_prefix("pg: ")}\n"
      end

      def quote_connstr(value)
        "'#{value.to_s.gsub(/[\\']/) { |c| "\\#{c}" }}'"
      end

      def connect_hash_to_string(hash)
        hash.map { |key, value| "#{key}=#{quote_connstr(value)}" }.join(" ")
      end

      def ping(*args, **settings)
        conninfo_parse(args.first) if args.first.is_a?(String) && args.first.match?(/=|:\/\//)
        new(*args, **settings).finish
        PQPING_OK
      rescue ConnectionBad => e
        e.connection.send(:ping_status)
      end

      def escape_string(string)
        Escape.string(string, Escape.standard_strings)
      end
      alias escape escape_string

      def escape_bytea(string)
        Escape.bytea(string, Escape.standard_strings, false)
      end

      def unescape_bytea(string)
        Escape.unbytea(PG.check_string(Escape.only_string(string)))
      end

      def quote_ident(name)
        name.is_a?(Array) ? name.map { |part| Escape.identifier(part) }.join(".") : Escape.identifier(name)
      end

      def isthreadsafe
        true
      end
    end

    attr_reader :type_map_for_queries, :type_map_for_results

    def initialize(*args, **settings)
      @info = resolve(args, settings)
      @type_map_for_queries = TypeMapAllStrings.new
      @type_map_for_results = TypeMapAllStrings.new
      @notice_receiver = nil
      @notice_processor = nil
      @verbosity = PQERRORS_DEFAULT
      @context = PQSHOW_CONTEXT_ERRORS
      @finished = false
      start
    end

    # -- the connection -----------------------------------------------------

    def finish
      live
      terminate
      drop
      @finished = true
      nil
    end
    alias close finish

    def finished?
      @finished
    end

    # A new session with the same settings. Type maps and notice handlers
    # stay.
    def reset
      terminate
      drop
      @finished = false
      start
      self
    end

    def status
      live
      @status
    end

    def transaction_status
      live
      return PQTRANS_UNKNOWN if @status != CONNECTION_OK
      @state == :idle ? @transaction : PQTRANS_ACTIVE
    end

    def parameter_status(name)
      live
      @parameters[PG.check_string(name)]&.dup
    end

    def server_version
      live
      version = @parameters["server_version"]
      raise ConnectionBad.new("PQserverVersion() can't get server version", connection: self) if version.nil? || @status != CONNECTION_OK
      PgDecode.server_version_num(version)
    end

    def protocol_version
      live
      3
    end

    def error_message
      live
      @error_message
    end

    def backend_pid
      live
      @pid
    end

    # The Socket itself, to wait on.
    def socket_io
      live
      @socket or raise ConnectionBad.new("PQsocket() can't get socket descriptor", connection: self)
    end

    def socket
      socket_io.fileno
    end

    def host
      live
      @info.host.dup
    end

    def port
      live
      @info.port
    end

    def db
      live
      @info.dbname.dup
    end

    def user
      live
      @info.user.dup
    end

    def pass
      live
      @password.dup
    end

    def options
      live
      @info.setting("options").dup
    end

    def conninfo
      live
      given = { "host" => host, "port" => port.to_s, "dbname" => db, "user" => user }
      Connection.conndefaults.each do |entry|
        value = given[entry[:keyword]] || @info[entry[:keyword]] || COMPILED[entry[:keyword]]
        value ? entry[:val] = value.dup : entry.delete(:val)
      end
    end

    def conninfo_hash
      conninfo.to_h { |entry| [entry[:keyword].to_sym, entry[:val]] }
    end

    def conndefaults
      Connection.conndefaults
    end

    def conndefaults_hash
      Connection.conndefaults_hash
    end

    def ssl_in_use?
      live
      false
    end

    def inspect
      base = to_s.delete_suffix(">")
      return "#{base} finished>" if finished?
      out = "#{base} host=#{host} port=#{port} user=#{user}"
      out << " status=CONNECTION_BAD" if @status != CONNECTION_OK
      state = %w[IDLE ACTIVE INTRANS INERROR UNKNOWN][transaction_status]
      out << " transaction_status=PQTRANS_#{state}" if state != "IDLE"
      out << ">"
    end

    # -- type maps, notices and messages ------------------------------------

    def type_map_for_queries=(type_map)
      @type_map_for_queries = check_type_map(type_map)
    end

    def type_map_for_results=(type_map)
      @type_map_for_results = check_type_map(type_map)
    end

    # Each returns the block it replaces.
    def set_notice_receiver(&block)
      live
      previous, @notice_receiver = @notice_receiver, block
      previous
    end

    def set_notice_processor(&block)
      live
      previous, @notice_processor = @notice_processor, block
      previous
    end

    def set_error_verbosity(verbosity)
      live
      previous, @verbosity = @verbosity, Integer(verbosity)
      previous
    end

    def set_error_context_visibility(context)
      live
      previous, @context = @context, Integer(context)
      previous
    end

    # -- encodings ------------------------------------------------------------

    def get_client_encoding
      live
      @parameters["client_encoding"].to_s
    end

    # Text stays UTF-8 on this client: only UTF8 is accepted.
    def set_client_encoding(name)
      live
      PG.check_string(Escape.only_string(name))
      unless PgConnInfo::UTF8_NAMES.split(",").include?(name.downcase)
        raise Error.new("invalid encoding name: #{name} (this client supports UTF8 only)\n", connection: self)
      end
      exec("SET client_encoding TO 'UTF8'") unless get_client_encoding == "UTF8"
      nil
    end
    alias client_encoding= set_client_encoding

    def internal_encoding
      Encoding::UTF_8
    end

    def external_encoding
      Encoding::UTF_8
    end

    # -- escaping -------------------------------------------------------------

    def escape_string(string)
      Escape.string(escapable(string), standard_strings?)
    end
    alias escape escape_string

    def escape_literal(string)
      string = escapable(string)
      text = Escape.string(string, true)
      string.include?("\\") ? " E'#{text.gsub("\\") { "\\\\" }}'" : "'#{text}'"
    end

    def escape_identifier(string)
      Escape.identifier(escapable(string))
    end

    def quote_ident(name)
      Connection.quote_ident(name)
    end

    def escape_bytea(string)
      Escape.bytea(string, standard_strings?, true)
    end

    def unescape_bytea(string)
      Connection.unescape_bytea(string)
    end

    # -- commands ---------------------------------------------------------------

    def exec(sql, params = nil, result_format = 0, type_map = nil, &block)
      return exec_params(sql, params, result_format, type_map, &block) if params
      run(block) { send_query(sql) }
    end
    alias query exec
    alias async_exec exec
    alias async_query exec
    alias sync_exec exec

    def exec_params(sql, params, result_format = 0, type_map = nil, &block)
      return exec(sql, &block) if params.nil?
      run(block) { send_query_params(sql, params, result_format, type_map) }
    end
    alias async_exec_params exec_params
    alias sync_exec_params exec_params

    def prepare(name, sql, param_types = nil, &block)
      run(block) { send_prepare(name, sql, param_types) }
    end
    alias async_prepare prepare
    alias sync_prepare prepare

    def exec_prepared(name, params = [], result_format = 0, type_map = nil, &block)
      run(block) { send_query_prepared(name, params, result_format, type_map) }
    end
    alias async_exec_prepared exec_prepared
    alias sync_exec_prepared exec_prepared

    def describe_prepared(name)
      run(nil) { send_describe_prepared(name) }
    end

    def describe_portal(name)
      run(nil) { send_describe_portal(name) }
    end

    def close_prepared(name)
      run(nil) { send_command("PQsendClosePrepared", :close, nil, PgWire.close("S", PG.check_string(name)) + PgWire.sync) }
    end

    def close_portal(name)
      run(nil) { send_command("PQsendClosePortal", :close, nil, PgWire.close("P", PG.check_string(name)) + PgWire.sync) }
    end

    def send_query(sql, params = nil, result_format = 0, type_map = nil)
      return send_query_params(sql, params, result_format, type_map) if params
      sql = text(sql)
      send_command("PQsendQuery", :simple, sql, PgWire.query(sql))
    end

    def send_query_params(sql, params, result_format = 0, type_map = nil)
      sql = text(sql)
      values, types, formats = encode(params, type_map)
      send_command("PQsendQueryParams", :extended, sql, parse_message("", sql, types) << run_messages("", values, formats, result_format))
    end

    def send_prepare(name, sql, param_types = nil)
      sql = text(sql)
      send_command("PQsendPrepare", :prepare, sql, parse_message(text(name), sql, param_types || []) << PgWire.sync)
    end

    def send_query_prepared(name, params = [], result_format = 0, type_map = nil)
      name = text(name)
      values, _types, formats = encode(params || [], type_map)
      send_command("PQsendQueryPrepared", :extended, nil, run_messages(name, values, formats, result_format))
    end

    def send_describe_prepared(name)
      send_command("PQsendDescribePrepared", :describe, nil, PgWire.describe("S", text(name)) + PgWire.sync)
    end

    def send_describe_portal(name)
      send_command("PQsendDescribePortal", :describe, nil, PgWire.describe("P", text(name)) + PgWire.sync)
    end

    # -- results ------------------------------------------------------------------

    # The next result, waiting for it, or nil once the command is over. The
    # wait raises when it finds the connection lost.
    def get_result
      result = next_result
      result.type_map = type_map_for_results if result
      result
    end
    alias async_get_result get_result
    alias sync_get_result get_result

    # The last result, checked; the ones before it are cleared. A COPY stops
    # the search, as in libpq.
    def get_last_result
      last = nil
      while (result = get_result)
        last&.clear
        last = result
        break if copy?(result)
      end
      last&.check
    end

    # Read and drop what is left of the current command. nil when there is
    # none, false when the connection is lost meanwhile.
    def discard_results
      live
      return if @status == CONNECTION_OK && @state == :idle
      socket_io
      begin
        while (result = next_result)
          put_copy_end("COPY terminated by new PQexec") if result.result_status == PGRES_COPY_IN
          nil while result.result_status == PGRES_COPY_OUT && get_copy_data
          result.clear
        end
        true
      rescue Error # the connection is lost
        false
      end
    end

    def is_busy
      live
      busy?
    end

    # Read what has arrived, without waiting.
    def consume_input
      live
      socket_io
      write_available
      raise ConnectionBad.new(@error_message, connection: self) unless read_available
      nil
    end

    # Wait until get_result won't. False on timeout.
    def block(timeout = nil)
      live
      stop = timeout && now + timeout
      while busy?
        left = stop && stop - now
        return false if left && left <= 0
        raise ConnectionBad.new("PQconsumeInput() #{@error_message}", connection: self) unless receive(left)
      end
      true
    end

    # A command is written before its send method returns, unless an exception
    # cut that short.
    def flush
      live
      send_rest
      raise Error.new(@error_message, connection: self) if @status != CONNECTION_OK
      true
    end

    def setnonblocking(_enabled)
      live
      nil
    end

    def isnonblocking
      false
    end
    alias nonblocking? isnonblocking

    # Ask the server, over a connection of its own, to stop the running
    # command. nil, or why the request couldn't be sent.
    def cancel
      live
      return "connection not open\n" if @key.nil? || @status != CONNECTION_OK
      socket = open_socket(@address || @info.host)
      begin
        socket.write([12 + @key.bytesize, 80877102, @pid].pack("NNN") << @key)
        socket.read(1)
      ensure
        socket.close
      end
      nil
    rescue ConnectionBad, SystemCallError => e
      e.message
    end

    # Commits when the block is left by return, break or throw too.
    def transaction
      earlier = $!
      exec("BEGIN")
      yield self
    rescue RollbackTransaction => error
      nil
    rescue Exception => error
      raise
    ensure
      # Some Fluxpinel builds show a killed thread only by a new $!.
      if error || Thread.current.status == "aborting" || ($! && !$!.equal?(earlier))
        cancel if transaction_status == PQTRANS_ACTIVE
        block
        exec("ROLLBACK")
      else
        exec("COMMIT")
      end
    end

    # -- LISTEN and NOTIFY --------------------------------------------------------

    def notifies
      live
      parse if @state == :idle
      @notifications.shift
    end

    # The channel of the next notification, or nil on timeout.
    def wait_for_notify(timeout = nil)
      live
      stop = timeout && now + timeout
      until (notification = notifies)
        left = stop && stop - now
        return if left && left <= 0
        socket_io.wait_readable(left) or next
        consume_input
      end
      yield(notification[:relname], notification[:be_pid], notification[:extra]) if block_given?
      notification[:relname]
    end
    alias notifies_wait wait_for_notify

    # -- COPY ---------------------------------------------------------------------

    # Runs a COPY and yields its result, for the block to put or get the data.
    def copy_data(sql, coder = nil)
      raise NotImplementedError, "coders for COPY rows are not supported" if coder
      result = exec(sql)
      case result.result_status
      when PGRES_COPY_IN then copy_data_in { yield result }
      when PGRES_COPY_OUT then copy_data_out { yield result }
      else raise ArgumentError, "SQL command is no COPY statement: #{sql}"
      end
    end

    # On a lost connection the data goes nowhere, and put_copy_end or the
    # result says so.
    def put_copy_data(data)
      copying(:copy_in)
      send_bytes("d".b << [data.bytesize + 4].pack("N") << data.b) if @status == CONNECTION_OK
      true
    end

    def put_copy_end(message = nil)
      copying(:copy_in)
      raise Error.new(@error_message, connection: self) if @status != CONNECTION_OK
      out = message ? PgWire.copy_fail(message) : PgWire.copy_done
      out += PgWire.sync if @command != :simple
      uninterrupted do
        @state = :busy
        add_unsent(out)
      end
      send_rest
      true
    end

    # One row's text, nil after the last one, or false when async and none
    # has arrived.
    def get_copy_data(async = false)
      copying(:copy_out)
      loop do
        uninterrupted do
          while (message = next_message)
            case message.kind
            when "d" then return message.body.b
            when "c", "E"
              @state = :busy
              handle(message) if message.kind == "E"
              return
            else
              handle(message)
            end
          end
        end
        return false if async
        raise ConnectionBad.new(@error_message, connection: self) unless receive
      end
    end

    private

    def copy_data_in
      begin
        yield
      rescue Exception => e
        begin
          put_copy_end("#{e.class.name} while copy data: #{e.message}")
        rescue Error
          nil # the first error is the one to report
        end
        discard_results
        raise e
      end
      begin
        put_copy_end
      rescue Error => e
        raise LostCopyState.new("#{e} (probably by executing another SQL query while running a COPY command)", connection: self)
      end
      get_last_result
    end

    def copy_data_out
      begin
        yield
      rescue Exception
        cancel
        discard_results
        raise
      end
      result = get_last_result
      return result if result && result.result_status == PGRES_COMMAND_OK
      discard_results
      raise LostCopyState.new("Lost COPY state (probably by executing another SQL query while running a COPY command)", connection: self) if result.nil?
      raise NotAllCopyDataRetrieved.new("Not all COPY data retrieved", connection: self)
    end

    # Valid UTF-8 for libpq's escaping, or an error of this connection.
    def escapable(string)
      live
      Escape.valid(text(string))
    rescue Error => e
      raise Error.new(e.message, connection: self) unless e.is_a?(ConnectionBad)
      raise
    end

    def live
      raise ConnectionBad.new("connection is closed", connection: self) if @finished
    end

    def now
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end

    def check_type_map(type_map)
      return type_map if type_map.is_a?(TypeMap)
      raise TypeError, "wrong argument type #{type_map.class} (expected PG::TypeMap)"
    end

    def standard_strings?
      live
      @parameters["standard_conforming_strings"] == "on"
    end

    # -- startup --------------------------------------------------------------------

    def resolve(args, settings)
      # The core reads five positional arguments in an order of its own.
      given = args.last.is_a?(Hash) ? args[0...-1] : args
      args = given + [nil, nil] + args.drop(5) if given.length == 5
      info = PgConnInfo.from_args(args, settings)
      info.set("fallback_application_name", $PROGRAM_NAME[0, 63]) if info["fallback_application_name"].nil?
      info.check!
      # Kept for reset and cancel, whatever the environment says by then.
      # Where to connect is kept unset too.
      PgConnInfo::KEYWORDS.each_slice(2) do |keyword, _|
        info.set(keyword, info.setting(keyword).dup) if info.present?(keyword) || KEPT.include?(keyword)
      end
      info.set("user", info.user.dup)
      info
    rescue ConnectionBad => e
      # libpq finds these two only when it connects, which ping reports.
      @bad_address = e.message.match?(/invalid port number|hostaddr is not a numeric/)
      raise ConnectionBad.new("#{e.message.delete_prefix("pg: ")}\n", connection: self)
    end

    def start
      @status = CONNECTION_BAD
      @state = :idle
      @transaction = PQTRANS_UNKNOWN
      @parser = PgWireParser.new
      @unsent = ""
      @parameters = {}
      @notifications = []
      @result = nil
      @pid = 0
      @key = nil
      @query = nil
      @command = nil
      @error_message = ""
      @refused_state = nil
      @answered = false
      @password = @info.password
      seconds = @info.setting("connect_timeout").to_i
      @deadline = seconds > 0 ? now + seconds : nil
      @socket = open_socket
      authenticate
      @status = CONNECTION_OK
    rescue ConnectionBad => e
      @error_message = e.message
      raise
    ensure
      @deadline = nil
      drop if @status != CONNECTION_OK
    end

    def place
      host = @info.host
      return "connection to server on socket \"#{host}/.s.PGSQL.#{@info.port}\" failed: " if host.start_with?("/")
      address = @address && @address != host ? " (#{@address})" : ""
      "connection to server at \"#{host}\"#{address}, port #{@info.port} failed: "
    end

    def refuse(message)
      raise ConnectionBad.new(place + message, connection: self)
    end

    def ping_status
      return @bad_address ? PQPING_NO_RESPONSE : PQPING_NO_ATTEMPT if @info.nil?
      return PQPING_REJECT if @refused_state == "57P03" # starting up or shutting down
      @answered || @refused_state ? PQPING_OK : PQPING_NO_RESPONSE
    end

    def open_socket(host = @info.host)
      return UNIXSocket.new("#{host}/.s.PGSQL.#{@info.port}") if host.start_with?("/")
      left = @deadline && @deadline - now
      refuse("timeout expired") if left && left <= 0
      socket = left ? TCPSocket.new(host, @info.port, connect_timeout: left) : TCPSocket.new(host, @info.port)
      socket.setsockopt(Socket::IPPROTO_TCP, Socket::TCP_NODELAY, 1)
      @address = socket.remote_address.ip_address
      socket
    rescue SocketError
      raise ConnectionBad.new("could not translate host name \"#{host}\" to address: nodename nor servname provided, or not known\n", connection: self)
    rescue Errno::ETIMEDOUT, IO::TimeoutError
      refuse("timeout expired")
    rescue SystemCallError => e
      reason = e.message.split(" - ").first
      hint = host.start_with?("/") ? "locally and accepting connections on that socket" : "on that host and accepting TCP/IP connections"
      refuse("#{reason}\n\tIs the server running #{hint}?\n")
    end

    # A message during startup, waiting for it.
    def startup_message
      until (message = next_message)
        left = @deadline && @deadline - now
        refuse("timeout expired") if left && (left <= 0 || !@socket.wait_readable(left))
        refuse(@error_message) unless left ? read_available : receive
      end
      message
    end

    def authenticate
      password = @password
      scram = PgScram.new("", password, SecureRandom.base64(18))
      sasl_started = sasl_open = authenticated = false
      send_bytes(PgWire.startup(@info.user, @info.dbname, @info.startup_params))
      loop do
        message = startup_message
        unless authenticated || "REv".include?(message.kind)
          refuse("expected authentication request from server, but received #{message.kind}\n")
        end
        case message.kind
        when "R"
          refuse("unexpected response from server; first received character was \"R\"\n") if authenticated
          @answered = true
          code = PgDecode.auth_code(message.body)
          case code
          when 0
            refuse("server sent AuthenticationOk before SCRAM authentication completed\n") if sasl_open
            authenticated = true
          when 3
            refuse("fe_sendauth: no password supplied\n") if password == ""
            send_bytes(PgWire.cleartext_password(password))
          when 10
            refuse("duplicate SASL authentication request\n") if sasl_started
            mechanisms = PgDecode.sasl_mechanisms(message.body)
            mechanisms = mechanisms.split(",") if mechanisms.is_a?(String)
            refuse("server offered SCRAM-SHA-256-PLUS authentication over a non-SSL connection\n") if mechanisms.include?("SCRAM-SHA-256-PLUS")
            refuse("none of the server's SASL authentication mechanisms are supported\n") unless mechanisms.include?("SCRAM-SHA-256")
            refuse("fe_sendauth: no password supplied\n") if password == ""
            send_bytes(PgWire.sasl_initial("SCRAM-SHA-256", scram.client_first))
            sasl_started = sasl_open = true
          when 11, 12
            refuse("fe_sendauth: invalid authentication request from server: AUTH_REQ_SASL_CONT without AUTH_REQ_SASL\n") unless sasl_started
            reply, sasl_open = scram_step(scram, PgDecode.sasl_data(message.body), code == 12)
            send_bytes(PgWire.sasl_response(reply)) unless reply.empty?
          when 5
            refuse("md5 authentication is not supported (configure scram-sha-256)\n")
          else
            refuse("authentication method #{code} not supported\n")
          end
        when "E"
          error = ErrorMessage.new(PgErrorResult.new(message.body))
          @refused_state = error.field(PG_DIAG_SQLSTATE)
          refuse(error.to_s)
        when "Z"
          track(message.body)
          return
        when "N", "S", "K"
          handle(message)
        when "v"
          refuse("unexpected message \"v\" during startup\n") if authenticated # else it is ignored
        else
          refuse("unexpected message \"#{message.kind}\" during startup\n")
        end
      end
    ensure
      scram.clear!
      @parser.compact!
    end

    # The answer to one SCRAM message, "" for none, and whether the exchange
    # goes on.
    def scram_step(scram, data, final)
      if scram.respond_to?(:exchange)
        reply = scram.exchange(data, final)
        refuse("#{scram.error}\n") unless scram.error.empty?
        refuse("AuthenticationSASLFinal received from server, but SASL authentication was not completed\n") if final && !scram.done?
        return [reply, !scram.done?]
      end
      if final
        refuse("incorrect server signature\n") unless scram.verify_server_final(data)
        return ["", false]
      end
      rounds = PgScram.attr_of(data, "i")
      refuse("malformed SCRAM message (invalid iteration count)\n") unless rounds.match?(/\A\s*\+?\d+\z/) && rounds.to_i.between?(1, 2**31 - 1)
      reply = scram.client_final(data)
      refuse("#{scram.error}\n") if reply.empty?
      [reply, true]
    end

    # -- the socket --------------------------------------------------------------------

    def drop
      @socket&.close
      @socket = nil
      @status = CONNECTION_BAD
      @unsent = ""
      @parser.clear!
    end

    # An exception from another thread, such as Timeout's, waits until the
    # block is over: it would lose track of what was written or read.
    def uninterrupted
      return yield if THROW_LOST
      Thread.handle_interrupt(Object => :never) { yield }
    end

    # Some Fluxpinel builds end an ensure block that a throw runs at its first
    # handle_interrupt, so they go without.
    THROW_LOST = begin
      lost = true
      catch(:done) do
        throw :done
      ensure
        Thread.handle_interrupt(Object => :never) { nil }
        lost = false
      end
      lost
    end
    private_constant :THROW_LOST

    def send_bytes(data)
      add_unsent(data)
      send_rest
    end

    def add_unsent(data)
      @unsent = @unsent.empty? ? data : @unsent.b << data.b
    end

    # Write all that is unsent, reading meanwhile so the server can't block on
    # us. An exception leaves the rest for the next call.
    def send_rest
      until write_available
        readable, = IO.select([@socket], [@socket])
        return if readable.any? && !read_available
      end
    rescue SystemCallError, IOError
      @unsent = ""
    end

    # Write what the socket takes now. True when nothing is left. A failed
    # write is no error yet: the server's reason may be waiting to be read.
    def write_available
      until @unsent.empty?
        blocked = uninterrupted do
          written = @socket.write_nonblock(@unsent, exception: false)
          @unsent = @unsent.byteslice(written, @unsent.bytesize - written) if written != :wait_writable
          written == :wait_writable
        end
        return false if blocked
      end
      true
    rescue SystemCallError, IOError
      @unsent = ""
      true
    end

    def terminate
      return if @status != CONNECTION_OK
      add_unsent(PgWire.terminate)
      write_available
    end

    # Wait for input and read it, writing what is unsent. False when the
    # connection is lost.
    def receive(timeout = nil)
      return false if @socket.nil?
      if write_available
        return true unless @socket.wait_readable(timeout)
      else
        readable, = IO.select([@socket], [@socket], nil, timeout)
        return true if readable.nil? || readable.empty?
      end
      read_available
    end

    def read_available
      uninterrupted do
        chunk = @socket.read_nonblock(65536, exception: false)
        lose(LOST) if chunk.nil?
        @parser.feed(chunk) if chunk.is_a?(String)
        !chunk.nil?
      end
    rescue Errno::ECONNRESET
      lose(LOST)
      false
    rescue SystemCallError, IOError => e
      lose("could not receive data from server: #{e.message}\n")
      false
    end

    # What was read before the loss is still parsed: it may hold the reason.
    def lose(message)
      parse if @status == CONNECTION_OK
      @error_message += message
      @lost_message = message
      @socket&.close
      @socket = nil
      @unsent = ""
      @status = CONNECTION_BAD
    end

    def next_message
      return unless @parser.try_next
      message = @parser.msg
      return message unless message.kind.empty?
      drop
      @state = :idle
      @error_message = "lost synchronization with server\n"
      raise ConnectionBad.new(@error_message, connection: self)
    end

    # -- commands -------------------------------------------------------------------------

    def text(string)
      string = string.to_str if !string.is_a?(String) && string.respond_to?(:to_str)
      PG.check_string(string.is_a?(String) ? utf8(string) : string)
    end

    def utf8(string)
      return string if string.encoding == Encoding::UTF_8 || string.encoding == Encoding::BINARY || string.ascii_only?
      string.encode(Encoding::UTF_8)
    end

    # Send, then the last result, or the block's value with it.
    def run(block)
      discard_results
      yield
      result = get_last_result
      return result unless block
      begin
        block.call(result)
      ensure
        result&.clear
      end
    end

    def send_command(function, command, query, message)
      live
      raise UnableToSend.new("#{function} #{@error_message = "no connection to the server\n"}", connection: self) if @status != CONNECTION_OK
      parse if @state == :idle
      raise UnableToSend.new("#{function} another command is already in progress\n", connection: self) if @state != :idle
      @error_message = ""
      @command = command
      @query = query
      uninterrupted do
        @state = :busy
        @result = nil
        add_unsent(message)
      end
      send_rest
      nil
    end

    # Values, type OIDs and format codes for the parameters. A Hash gives
    # its own :value, :type and :format.
    def encode(params, type_map)
      raise TypeError, "wrong argument type #{params.class} (expected Array)" unless params.is_a?(Array)
      raise ArgumentError, "too many parameters: #{params.length}; the protocol allows 65535" if params.length > 65535
      types = []
      formats = []
      encoders = (type_map || type_map_for_queries).query_param_encoders(params)
      values = params.each_with_index.map do |value, i|
        encoder = encoders[i]
        if encoder
          types << encoder.oid
          formats << encoder.format
          value = encoder.encode(value) unless value.nil?
        elsif value.is_a?(Hash)
          types << value[:type].to_i
          formats << value[:format].to_i
          value = value[:value]
        else
          types << 0
          formats << 0
        end
        value.nil? ? nil : parameter(value.to_s, formats.last)
      end
      [values, types, formats]
    end

    # Only a binary value may hold a NUL byte.
    def parameter(value, format)
      format == 0 ? text(value) : utf8(value)
    end

    def parse_message(name, sql, types)
      buffer = PgWire.parse(name, sql)
      return buffer if types.all? { |type| type.to_i == 0 }
      # In place of the count of 0 that parse wrote.
      buffer = buffer.byteslice(0, buffer.bytesize - 2) << [types.length, *types.map(&:to_i)].pack("nN*")
      buffer[1, 4] = [buffer.bytesize - 1].pack("N")
      buffer
    end

    # Bind to the unnamed portal, Describe, Execute, Sync.
    def run_messages(statement, values, formats, result_format)
      return PgWire.bind("", statement, values) << PgWire::PORTAL_TAIL if result_format == 0 && formats.all?(0)
      body = "\0".b << statement.b << "\0" << [formats.length, *formats, values.length].pack("n*")
      values.each { |value| value.nil? ? body << [-1].pack("l>") : body << [value.bytesize].pack("N") << value.b }
      body << [1, result_format].pack("n2")
      "B".b << [body.bytesize + 4].pack("N") << body << PgWire::PORTAL_TAIL
    end

    # -- results ------------------------------------------------------------------------------

    def busy?
      parse
      @state == :busy && !@socket.nil?
    end

    # The next result, before type_map_for_results applies.
    def next_result
      block
      if @status != CONNECTION_OK && (@state == :copy_in || @state == :copy_out)
        # The server's reason may have arrived before the loss.
        @state = :busy
        parse
      end
      case @state
      when :idle
        nil
      when :busy
        # Only a lost connection ends the wait here.
        @state = :idle
        Result.new(self, PGRES_FATAL_ERROR, ErrorMessage.from_client(@lost_message))
      when :ready
        uninterrupted do
          result, @result = @result, nil
          @state = { PGRES_COPY_IN => :copy_in, PGRES_COPY_OUT => :copy_out }.fetch(result.result_status, :busy)
          result
        end
      else
        # A COPY goes on until its data is over.
        Result.new(self, @state == :copy_in ? PGRES_COPY_IN : PGRES_COPY_OUT)
      end
    end

    def copy?(result)
      result.result_status == PGRES_COPY_IN || result.result_status == PGRES_COPY_OUT
    end

    def copying(state)
      live
      raise Error.new("no COPY in progress\n", connection: self) if @state != state
    end

    # Handle messages up to the end of one result.
    def parse
      uninterrupted do
        while (@state == :idle || @state == :busy) && (message = next_message)
          handle(message)
        end
      end
    end

    def handle(message)
      body = message.body
      case message.kind
      when "D"
        return desynchronized("DataRow without RowDescription") if @result.nil?
        values, nulls = @result.storage
        width = @result.nfields
        count = PgDecode.decode_row_into(body, 0, body.bytesize, width, values, nulls) < 0 ? -1 : @parser.drain_data_rows(width, values, nulls)
        return desynchronized("malformed DataRow message") if count < 0
        @result.add_rows(count + 1)
      when "T"
        described = @command == :describe
        @result ||= Result.new(self, described ? PGRES_COMMAND_OK : PGRES_TUPLES_OK)
        @result.set_fields(body)
        ready(@result) if described
      when "C"
        @result ||= Result.new(self, PGRES_COMMAND_OK)
        @result.tag = PgDecode.command_tag(body)
        ready(@result)
      when "Z"
        track(body)
        @state = :idle
      when "E"
        return notice(body) if @state == :idle
        ready(server_error(body))
      when "N"
        notice(body)
      when "S"
        name, value = PgDecode.parameter_status(body)
        @parameters[name] = value
        Escape.standard_strings = value == "on" if name == "standard_conforming_strings"
      when "A"
        channel, extra = body.byteslice(4, body.bytesize - 4).force_encoding("UTF-8").split("\0", -1)
        @notifications << { relname: channel, be_pid: body.unpack1("N"), extra: extra }
      when "K"
        @pid = body.unpack1("N")
        @key = body.byteslice(4, body.bytesize - 4)
      when "I"
        ready(Result.new(self, PGRES_EMPTY_QUERY))
      when "1"
        ready(Result.new(self, PGRES_COMMAND_OK)) if @command == :prepare
      when "3"
        ready(Result.new(self, PGRES_COMMAND_OK)) if @command == :close
      when "n"
        ready(@result || Result.new(self, PGRES_COMMAND_OK)) if @command == :describe
      when "t"
        @result = Result.new(self, PGRES_COMMAND_OK)
        @result.param_types = PgDecode.param_types(body)
      when "G", "H"
        ready(Result.new(self, message.kind == "G" ? PGRES_COPY_IN : PGRES_COPY_OUT))
        @result.copy_formats(body)
      when "2", "d", "c"
        nil
      else
        desynchronized("unexpected message \"#{message.kind}\" from server")
      end
    end

    def ready(result)
      @result = result
      @state = :ready
    end

    def track(body)
      @transaction = { "I" => PQTRANS_IDLE, "T" => PQTRANS_INTRANS, "E" => PQTRANS_INERROR }.fetch(body, PQTRANS_UNKNOWN)
    end

    # The stream can't be trusted past this message: the session ends, and the
    # running command's result is this error.
    def desynchronized(what)
      drop
      @error_message = @lost_message = "#{what}\n"
      @result = nil
      @state = :busy if @state == :ready
    end

    def server_error(body)
      error = ErrorMessage.new(PgErrorResult.new(body), query: @query, verbosity: @verbosity, context: @context)
      @error_message += error.to_s
      Result.new(self, PGRES_FATAL_ERROR, error)
    end

    # To the receiver as a Result, else to the processor as text, else to
    # standard error, as libpq does.
    def notice(body)
      error = ErrorMessage.new(PgErrorResult.new(body), fatal: false, verbosity: @verbosity, context: @context)
      if @notice_receiver
        result = Result.new(self, PGRES_NONFATAL_ERROR, error)
        @notice_receiver.call(result)
        result.clear
      elsif @notice_processor
        @notice_processor.call(error.to_s)
      else
        $stderr.write(error.to_s)
      end
    end
  end
end
