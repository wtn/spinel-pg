require "pg/gem/coder"

# Type maps pick the coder for each query parameter and result column.
# nil means none: a parameter goes as its to_s, a value comes as a String.
module PG
  class TypeMap
    # One coder or nil for each parameter.
    def query_param_encoders(params)
      Array.new(params.length)
    end

    # One coder or nil for each column of the result.
    def result_decoders(result)
      Array.new(result.nfields)
    end
  end

  class TypeMapAllStrings < TypeMap; end

  # For type maps that hand a value they have no coder for to another map.
  module DefaultTypeMappable
    def default_type_map
      @default_type_map ||= TypeMapAllStrings.new
    end

    def default_type_map=(type_map)
      raise TypeError, "wrong argument type #{type_map.class} (expected PG::TypeMap)" unless type_map.is_a?(TypeMap)
      @default_type_map = type_map
    end

    def with_default_type_map(type_map)
      self.default_type_map = type_map
      self
    end

    def query_param_encoders(params)
      defaults = default_type_map.query_param_encoders(params)
      params.each_with_index.map { |value, i| encoder_for(value, i) || defaults[i] }
    end

    def result_decoders(result)
      defaults = default_type_map.result_decoders(result)
      Array.new(result.nfields) { |column| decoder_for(result, column) || defaults[column] }
    end

    private

    def encoder_for(_value, _index)
      nil
    end

    def decoder_for(_result, _column)
      nil
    end
  end

  # By the class of the parameter, or the nearest ancestor with a coder. A
  # Proc or Symbol in place of a coder is asked for one with the value.
  class TypeMapByClass < TypeMap
    include DefaultTypeMappable

    def initialize
      @coders = {}
      @found = {}
    end

    def [](klass)
      @coders[klass]
    end

    def []=(klass, coder)
      @found = {}
      coder.nil? ? @coders.delete(klass) : @coders[klass] = coder
    end

    def coders
      @coders.dup
    end

    def result_decoders(_result)
      raise NotImplementedError, "type map #{self.class} is not suitable to map result values"
    end

    private

    def encoder_for(value, _index)
      klass = value.class
      coder = @found.fetch(klass) { @found[klass] = @coders[klass.ancestors.find { |ancestor| @coders.key?(ancestor) }] }
      return coder if coder.nil? || coder.is_a?(Coder)
      coder.is_a?(Symbol) ? send(coder, value) : coder.call(value)
    end
  end

  # By position.
  class TypeMapByColumn < TypeMap
    include DefaultTypeMappable

    attr_reader :coders

    def initialize(coders)
      @coders = coders.dup.freeze
    end

    def oids
      coders.map { |coder| coder&.oid }
    end

    def query_param_encoders(params)
      check_size(params.length)
      super
    end

    def result_decoders(result)
      check_size(result.nfields)
      super
    end

    def inspect
      "#<#{self.class} #{coders.map { |coder| coder ? coder.inspect_short : "nil" }.join(" ")}>"
    end

    private

    def encoder_for(_value, index)
      coders[index]
    end

    def decoder_for(_result, column)
      coders[column]
    end

    # The gem says "result fields" of query parameters too.
    def check_size(count)
      return if count == coders.length
      raise ArgumentError, "number of result fields (#{count}) does not match number of mapped columns (#{coders.length})"
    end
  end

  # By the type OID and format of the result column.
  class TypeMapByOid < TypeMap
    include DefaultTypeMappable

    def initialize
      @coders = [{}, {}]
    end

    def add_coder(coder)
      raise ArgumentError, "invalid format code #{coder.format}" unless coder.format.between?(0, 1)
      @coders[coder.format][coder.oid] = coder
      self
    end

    def rm_coder(format, oid)
      raise ArgumentError, "invalid format code #{format}" unless format.between?(0, 1)
      @coders[format].delete(oid)
    end

    def coders
      @coders.flat_map(&:values)
    end

    def query_param_encoders(_params)
      raise NotImplementedError, "type map #{self.class} is not suitable to map query params"
    end

    def build_column_map(result)
      TypeMapByColumn.new(result_decoders(result))
    end

    private

    def decoder_for(result, column)
      @coders[result.fformat(column)][result.ftype(column)]
    end
  end
end
