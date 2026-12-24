require "pg/gem/coder"
require "pg/gem/escape"

# Encoders to PostgreSQL's text format. nil is NULL, and stays nil.
module PG
  module TextEncoder
    class String < SimpleEncoder
      def encode(value)
        value&.to_s
      end
    end

    class Integer < SimpleEncoder
      def encode(value)
        return if value.nil?
        value.is_a?(::Integer) || value.is_a?(::Float) ? value.to_s : value.to_i.to_s
      end
    end

    class Float < SimpleEncoder
      def encode(value)
        value&.to_f&.to_s&.sub(/(?:\.0)?e\+?/, "e")
      end
    end

    class Numeric < SimpleEncoder
      def encode(value)
        defined?(::BigDecimal) && value.is_a?(::BigDecimal) ? value.to_s("F") : value&.to_s
      end
    end

    class Boolean < SimpleEncoder
      def encode(value)
        value == true ? "t" : value == false ? "f" : value&.to_s
      end
    end

    class Bytea < SimpleEncoder
      def encode(value)
        value && "\\x#{value.to_s.unpack1("H*")}"
      end
    end

    class Identifier < SimpleEncoder
      def encode(value)
        return if value.nil?
        value.is_a?(::Array) ? value.map { |part| Escape.identifier(part) }.join(".") : Escape.identifier(value)
      end
    end

    class JSON < SimpleEncoder
      def encode(value)
        require "json"
        ::JSON.generate(value)
      end
    end

    class Date < SimpleEncoder
      def encode(value)
        value.respond_to?(:gregorian) ? value.gregorian.strftime("%Y-%m-%d") : value
      end
    end

    class TimestampWithoutTimeZone < SimpleEncoder
      def encode(value)
        value.respond_to?(:strftime) ? value.strftime("%Y-%m-%d %H:%M:%S.%N") : value
      end
    end

    class TimestampUtc < SimpleEncoder
      def encode(value)
        value.respond_to?(:getutc) ? value.getutc.strftime("%Y-%m-%d %H:%M:%S.%N") : value
      end
    end

    class TimestampWithTimeZone < SimpleEncoder
      def encode(value)
        value.respond_to?(:strftime) ? value.strftime("%Y-%m-%d %H:%M:%S.%N %:z") : value
      end
    end

    # A Ruby Array as an array literal, nested to any depth, or to
    # dimensions: an Array below that is an element.
    class Array < CompositeEncoder
      SPECIAL = /["\\{}\s]/

      def encode(value)
        value.is_a?(::Array) ? literal(value, 1) : value&.to_s
      end

      private

      def literal(array, depth)
        check_depth(depth) if array.empty?
        out = +"{"
        array.each_with_index do |element, i|
          out << delimiter if i > 0
          out << element_text(element, depth)
        end
        out << "}"
      end

      def element_text(element, depth)
        return literal(element, depth + 1) if element.is_a?(::Array) && (dimensions.nil? || depth < dimensions)
        check_depth(depth)
        return "NULL" if element.nil?
        text = elements_type ? elements_type.encode(element).to_s : element.to_s
        return text if !needs_quotation? || !quote?(text)
        "\"#{text.gsub(/["\\]/) { |c| "\\#{c}" }}\""
      end

      def check_depth(depth)
        return if dimensions.nil? || depth == dimensions
        raise ArgumentError, "less array dimensions to encode (#{depth}) than expected (#{dimensions})"
      end

      def quote?(text)
        text.empty? || text.include?(delimiter) || SPECIAL.match?(text) || text.casecmp?("NULL")
      end
    end
  end
end
