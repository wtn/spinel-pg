# Escaping, as libpq's PQescapeStringConn, PQescapeByteaConn,
# PQunescapeBytea and PQescapeIdentifier do it.
module PG
  module Escape
    # The last connection to report standard_conforming_strings settles how
    # the class methods treat a backslash, as in libpq. Off until one does.
    @standard_strings = false

    class << self
      attr_accessor :standard_strings

      def string(str, standard)
        str = check_text(str)
        standard ? str.gsub("'", "''") : str.gsub(/['\\]/) { |c| c + c }
      end

      def bytea(str, standard, hex)
        only_string(str)
        slash = standard ? "\\" : "\\\\"
        return "#{slash}x#{str.unpack1("H*")}".b if hex
        str.b.gsub(/['\\\x00-\x1f\x7f-\xff]/n) do |c|
          case c
          when "'" then "''"
          when "\\" then slash + slash
          else slash + c.ord.to_s(8).rjust(3, "0")
          end
        end
      end

      # Both of the server's output formats: "\x" and hex digits, or bytes
      # with "\\" and "\ooo" escapes.
      def unbytea(str)
        if str.start_with?("\\x")
          digits = str.byteslice(2, str.bytesize - 2).b
          # A digit with none after it goes, and what follows it.
          digits = digits.scan(/\h./mn).grep(/\A\h\h/n).join unless digits.match?(/\A\h*\z/)
          return [digits[0, digits.length / 2 * 2]].pack("H*")
        end
        str.b.gsub(/\\(?:([0-3][0-7][0-7])|(.?))/mn) { $1 ? $1.to_i(8).chr : $2 }
      end

      def identifier(name)
        name = PG.check_string(name)
        "\"#{name.gsub("\"", "\"\"")}\""
      end

      # UTF-8 text, which libpq checks for a connection.
      def valid(str)
        str = str.dup.force_encoding(Encoding::UTF_8) if str.encoding == Encoding::BINARY
        check_text(str)
      end

      # For the calls where the gem takes no to_str.
      def only_string(str)
        return str if str.is_a?(String)
        raise TypeError, "wrong argument type #{str.nil? ? "nil" : str.class} (expected String)"
      end

      private

      def check_text(str)
        str = PG.check_string(str)
        return str if str.valid_encoding?
        raise Error.new("incomplete multibyte character\n") if str.b.match?(/[\xc2-\xdf]\z|[\xe0-\xef][\x80-\xbf]?\z|[\xf0-\xf4][\x80-\xbf]{0,2}\z/n)
        raise Error.new("invalid multibyte character\n")
      end
    end
  end

  # A String without a NUL byte, which libpq would end the text at.
  def self.check_string(str)
    str = str.to_str if !str.is_a?(String) && str.respond_to?(:to_str)
    raise TypeError, "no implicit conversion of #{str.nil? ? "nil" : str.class} into String" unless str.is_a?(String)
    raise ArgumentError, "string contains null byte" if str.b.include?("\0")
    str
  end
end
