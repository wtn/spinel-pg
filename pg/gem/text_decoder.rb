require "date"
require "bigdecimal"
require "pg/gem/coder"
require "pg/gem/escape"

# Decoders from PostgreSQL's text format.
module PG
  module TextDecoder
    class String < SimpleDecoder; end

    class Integer < SimpleDecoder
      def decode(value, _tuple = nil, _field = nil)
        value&.to_i
      end
    end

    class Float < SimpleDecoder
      SPECIAL = { "NaN" => ::Float::NAN, "Infinity" => ::Float::INFINITY, "-Infinity" => -::Float::INFINITY }.freeze

      def decode(value, _tuple = nil, _field = nil)
        return if value.nil?
        SPECIAL[value] || value.to_f
      end
    end

    class Numeric < SimpleDecoder
      def decode(value, _tuple = nil, _field = nil)
        value && BigDecimal(value)
      end
    end

    class Boolean < SimpleDecoder
      def decode(value, _tuple = nil, _field = nil)
        value && value == "t"
      end
    end

    class Bytea < SimpleDecoder
      def decode(value, _tuple = nil, _field = nil)
        value && Escape.unbytea(value)
      end
    end

    class JSON < SimpleDecoder
      def decode(value, _tuple = nil, _field = nil)
        return if value.nil?
        require "json"
        ::JSON.parse(value)
      end
    end

    # Text that isn't a date of the years 0 to 9999, such as "infinity",
    # stays a String.
    class Date < SimpleDecoder
      def decode(value, _tuple = nil, _field = nil)
        return if value.nil?
        match = /\A(\d{4})-(\d\d)-(\d\d)\z/.match(value)
        return value unless match
        ::Date.new(match[1].to_i, match[2].to_i, match[3].to_i, ::Date::GREGORIAN)
      end
    end

    # A time with an offset keeps it. One without is read as flags say, UTC
    # or local, and returned in UTC or local time.
    class Timestamp < SimpleDecoder
      FORMAT = /\A(\d{4,})-(\d\d)-(\d\d) (\d\d):(\d\d):(\d\d)(?:\.(\d{1,9})\d*)?(?:([+-])(\d\d)(?::?(\d\d))?(?::?(\d\d))?)?( BC)?\z/

      def decode(value, _tuple = nil, _field = nil)
        return if value.nil?
        match = FORMAT.match(value)
        return value unless match
        year = match[1].to_i
        year = 1 - year if match[12]
        month, day, hour, minute = match[2].to_i, match[3].to_i, match[4].to_i, match[5].to_i
        usec = fraction(match[7])
        if match[8]
          offset = match[9].to_i * 3600 + match[10].to_i * 60 + match[11].to_i
          return Time.new(year, month, day, hour, minute, match[6].to_i + Rational(usec, 1000000), match[8] == "-" ? -offset : offset)
        end
        time = flags & TIMESTAMP_DB_LOCAL == 0 ? Time.utc(year, month, day, hour, minute, match[6].to_i, usec) : Time.local(year, month, day, hour, minute, match[6].to_i, usec)
        flags & TIMESTAMP_APP_LOCAL == 0 ? time.utc : time.localtime
      end

      private

      # Microseconds, the server's precision, as an Integer.
      def fraction(digits)
        return 0 if digits.nil?
        digits.length <= 6 ? digits.ljust(6, "0").to_i : Rational(digits.ljust(9, "0").to_i, 1000)
      end
    end

    TimestampWithTimeZone = Timestamp

    class TimestampUtc < Timestamp
      def initialize(hash = nil, **attributes)
        super(**(hash || attributes), flags: TIMESTAMP_DB_UTC | TIMESTAMP_APP_UTC)
      end
    end

    class TimestampUtcToLocal < Timestamp
      def initialize(hash = nil, **attributes)
        super(**(hash || attributes), flags: TIMESTAMP_DB_UTC | TIMESTAMP_APP_LOCAL)
      end
    end

    class TimestampLocal < Timestamp
      def initialize(hash = nil, **attributes)
        super(**(hash || attributes), flags: TIMESTAMP_DB_LOCAL | TIMESTAMP_APP_LOCAL)
      end
    end

    TimestampWithoutTimeZone = TimestampLocal

    # "schema"."table" to its parts.
    class Identifier < SimpleDecoder
      PART = /((?:"(?:[^"]|"")*+(?:"|\z)|[^."])*+)(\.|\z)/

      def decode(value, _tuple = nil, _field = nil)
        return if value.nil?
        parts = []
        pos = 0
        loop do
          part = PART.match(value, pos)
          parts << part[1].gsub(/"((?:[^"]|"")*+)(?:"|\z)/) { $1.gsub("\"\"", "\"") }
          return parts if part[2] == ""
          pos = part.end(0)
        end
      end
    end

    # An array literal to nested Arrays. Explicit bounds ("[0:1]={a,b}") are
    # read past. Text that isn't an array literal gives [], as in the gem,
    # or raises with FORMAT_ERROR_TO_RAISE.
    class Array < CompositeDecoder
      def decode(value, tuple = -1, field = -1)
        return if value.nil?
        if flags & FORMAT_ERROR_MASK == FORMAT_ERROR_TO_RAISE
          start = checked_start(value)
        else
          start = value.start_with?("[") ? value.index("=").to_i + 1 : 0
        end
        return [] if value[start] != "{"
        integers = parse_integers(value, start) if elements_type.instance_of?(TextDecoder::Integer)
        return integers if integers
        parse(value, start + 1, /[{}"#{Regexp.escape(delimiter)}]/, tuple, field)
      end

      private

      # The position of the opening brace in a well-formed literal.
      def checked_start(value)
        bounds = value[/\A\s*(?:\[[\d+:-]*\]\s*)*/]
        start = bounds.length
        raise TypeError, "missing \"]\" in array dimensions" if value[start] == "["
        if bounds.include?("[")
          raise TypeError, "missing assignment operator" if value[start] != "="
          start = value.index(/\S|\z/, start + 1)
        end
        raise TypeError, "array value must start with \"{\" or dimension information" if value[start] != "{"
        raise TypeError, "malformed array literal: Junk after closing right brace." if value.match?(/\S/, closing_brace(value, start) + 1)
        start
      end

      def closing_brace(value, pos)
        depth = 0
        while (pos = value.index(/["{}]/, pos))
          if value[pos] == "\""
            _, pos = quoted_text(value, pos + 1)
            break if pos.nil?
            next
          end
          depth += value[pos] == "{" ? 1 : -1
          return pos if depth == 0
          pos += 1
        end
        raise TypeError, "premature end of the array string"
      end

      # Integers alone read as JSON, which makes no String per element. nil
      # for text that doesn't.
      def parse_integers(value, start)
        return unless delimiter == "," && value.match?(/\G[{}0-9,\-NUL]+\z/, start)
        require "json"
        ::JSON.parse(value[start..].tr("{}", "[]").gsub("NULL", "null"))
      rescue ::JSON::ParserError
        nil
      end

      # One pass with a stack of open arrays. What was read so far when the
      # literal is cut off.
      def parse(value, pos, stops, tuple, field)
        stack = [[]]
        quoted = nil # the element's text up to its last closing quote
        nested = false # the element was an array
        while (stop = value.index(stops, pos))
          text = value[pos, stop - pos]
          case char = value[stop]
          when "\""
            inside, pos = quoted_text(value, stop + 1)
            break if inside.nil?
            quoted = "#{quoted}#{text}#{inside}"
            next
          when "{"
            stack.last << (array = [])
            stack << array
            quoted = nil
            nested = false
          else
            empty = char == "}" && stop == pos && quoted.nil? && value[stop - 1] == "{"
            if quoted
              stack.last << element(quoted + text, tuple, field) unless nested
            elsif !nested && !empty
              stack.last << (text == "NULL" ? nil : element(text, tuple, field))
            end
            quoted = nil
            nested = char == "}"
            done = stack.pop if nested
            return done if stack.empty?
          end
          pos = stop + 1
        end
        stack.first
      end

      # The text up to the closing quote and the position after it.
      def quoted_text(value, pos)
        out = +""
        while (stop = value.index(/["\\]/, pos))
          out << value[pos, stop - pos]
          return [out, stop + 1] if value[stop] == "\""
          out << value[stop + 1].to_s
          pos = stop + 2
        end
        nil
      end

      def element(text, tuple, field)
        elements_type ? elements_type.decode(text, tuple, field) : text
      end
    end
  end
end
