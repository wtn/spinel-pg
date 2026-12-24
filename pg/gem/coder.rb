# Coders convert one value between Ruby and PostgreSQL's text format.
module PG
  class Coder
    TIMESTAMP_DB_UTC = 0
    TIMESTAMP_DB_LOCAL = 1
    TIMESTAMP_APP_UTC = 0
    TIMESTAMP_APP_LOCAL = 2
    FORMAT_ERROR_MASK = 12
    FORMAT_ERROR_TO_RAISE = 4
    FORMAT_ERROR_TO_STRING = 8
    FORMAT_ERROR_TO_PARTIAL = 12

    attr_accessor :name
    attr_reader :oid, :format, :flags

    def initialize(hash = nil, **attributes)
      @oid = 0
      @format = 0
      @flags = 0
      @name = nil
      (hash || attributes).each { |key, value| public_send("#{key}=", value) }
    end

    def oid=(oid)
      @oid = Integer(oid)
    end

    def format=(format)
      @format = Integer(format)
    end

    def flags=(flags)
      @flags = Integer(flags)
    end

    def to_h
      { oid: oid, format: format, flags: flags, name: name }
    end

    def dup
      self.class.new(**to_h)
    end

    def ==(other)
      self.class == other.class && to_h == other.to_h
    end

    def marshal_dump
      Marshal.dump(to_h)
    end

    def marshal_load(str)
      initialize(**Marshal.load(str))
    end

    def inspect
      parts = [to_s.delete_suffix(">")]
      parts << name.inspect if name
      parts << "oid=#{oid}" unless oid == 0
      parts << "format=#{format}" unless format == 0
      "#{parts.join(" ")}>"
    end

    def inspect_short
      kind = format == 0 ? "T" : format == 1 ? "B" : format.to_s
      kind += "E" if respond_to?(:encode)
      kind += "D" if respond_to?(:decode)
      "#{name || self.class.name}:#{kind}"
    end
  end

  class SimpleCoder < Coder; end

  class SimpleEncoder < SimpleCoder
    def encode(value)
      value
    end
  end

  class SimpleDecoder < SimpleCoder
    def decode(value, _tuple = nil, _field = nil)
      value
    end
  end

  # A coder for a value made of others, such as an array.
  class CompositeCoder < Coder
    attr_accessor :elements_type, :dimensions
    attr_reader :delimiter
    attr_writer :needs_quotation

    def initialize(hash = nil, **attributes)
      @elements_type = nil
      @dimensions = nil
      @delimiter = ","
      @needs_quotation = true
      # Spinel doesn't find these setters from the parent's public_send.
      rest = (hash || attributes).dup
      self.elements_type = rest.delete(:elements_type) if rest.key?(:elements_type)
      self.dimensions = rest.delete(:dimensions) if rest.key?(:dimensions)
      self.needs_quotation = rest.delete(:needs_quotation) if rest.key?(:needs_quotation)
      self.delimiter = rest.delete(:delimiter) if rest.key?(:delimiter)
      super(rest)
    end

    def delimiter=(delimiter)
      raise ArgumentError, "delimiter size must be one byte" if delimiter.bytesize != 1
      @delimiter = delimiter
    end

    def needs_quotation?
      @needs_quotation
    end

    def to_h
      hash = super.merge(elements_type: elements_type, needs_quotation: needs_quotation?, delimiter: delimiter)
      hash[:dimensions] = dimensions if dimensions
      hash
    end
  end

  class CompositeEncoder < CompositeCoder; end
  class CompositeDecoder < CompositeCoder; end
end
