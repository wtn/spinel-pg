# The coders alone, with no server.
require_relative "support"
require "bigdecimal"
require "date"

D = PG::TextDecoder; E = PG::TextEncoder
[[D::Integer, %w[1 -5 123456789012345678901234567890 0]], [D::Float, %w[1.5 NaN Infinity -Infinity 1e10 3]], [D::Numeric, %w[1.50 NaN 100 -0.001 Infinity]], [D::Boolean, %w[t f]],
 [D::Date, ["2020-02-29", "infinity", "-infinity", "0044-03-15 BC", "12345-01-02", "junk"]], [D::Bytea, ["\\x4142", "a\\\\"]], [D::JSON, ['{"a":[1,null]}', "3"]], [D::Identifier, ["abc", "\"a\"\"b\".\"c\"", "a.b"]],
 [D::String, ["x"]]].each { |k, vs| vs.each { |v| t("#{k} #{v}") { x = k.new.decode(v); [x, x.class] } } }
[D::Timestamp, D::TimestampUtc, D::TimestampUtcToLocal, D::TimestampLocal, D::TimestampWithTimeZone, D::TimestampWithoutTimeZone].each { |k| ["2020-02-29 01:02:03", "2020-02-29 01:02:03.5", "2020-02-29 01:02:03.123456+05:30", "2020-02-29 01:02:03.000001-08", "0044-03-15 01:02:03 BC", "infinity", "-infinity", "junk", "2020-02-29", "12345-01-02 00:00:00", "1883-01-01 00:00:00-07:52:58"].each { |v| t("#{k} #{v}") { x = k.new.decode(v); x.is_a?(Time) ? [x.strftime("%Y-%m-%d %H:%M:%S.%N %:z"), x.utc?] : x } } }
t("nils") { [D::Integer, D::Float, D::Boolean, D::Numeric, D::Date, D::TimestampUtc, D::Bytea, D::Array].map { |k| k.new.decode(nil) rescue $!.class } }
["{}", "{1,2}", "{a,NULL,\"NULL\",\"\"}", "{{1,2},{3,4}}", "{\"a\\\"b\",\"c\\\\d\",\" e \"}", "[0:1]={a,b}", "{\"a,b\",c}", "{null}", "[1:1][2:3]={{a,b}}", "{{},{}}", "{\"{}\",é}", "{a b}", "{a\\,b,c}", "junk", "{a", "", "{a}x", "{\"a", "{a,}", "{a}}"].each { |s| t("dec arr #{s}") { D::Array.new.decode(s) } }
t("dec arr int") { D::Array.new(elements_type: D::Integer.new).decode("{1,{2,NULL}}") }
["{1,2}", "{}", "{-1,NULL,99999999999999999999}", "[0:1]={3,4}", "{\"5\",6}", "{007,8}", "{{1},{2}}"].each { |s| t("dec arr int #{s}") { D::Array.new(elements_type: D::Integer.new).decode(s) } }
t("dec arr box") { D::Array.new(delimiter: ";").decode("{(1,2),(3,4);(5,6),(7,8)}") }
[[], [1, 2], ["a", nil, "NULL", "null", ""], [[1, 2], [3]], ["a\"b", "c\\d", " e", "f,g", "{", "h i", "\t", "a;b", "\v", "\f"], [true, 1.5], [:a], nil, "x", 5].each { |a| t("enc arr #{a.inspect}") { [E::Array.new.encode(a), E::Array.new(delimiter: ";").encode(a), E::Array.new(needs_quotation: false).encode(a)] } }
t("enc arr int") { E::Array.new(elements_type: E::Integer.new).encode([1, nil, "3", [4, 5.7]]) }
t("enc arr bool") { E::Array.new(elements_type: E::Boolean.new).encode([true, false, nil]) }
t("enc int") { [5, "7", 5.9, 2**80].map { |v| E::Integer.new.encode(v) } }
t("enc int bad") { E::Integer.new.encode("x") }
t("enc bool") { [true, false, "x"].map { |v| E::Boolean.new.encode(v) } }
t("enc float") { [1.5, 1e20, Float::NAN, Float::INFINITY, 3, 1e-10].map { |v| E::Float.new.encode(v) } }
t("enc num") { require "bigdecimal"; [BigDecimal("1.50"), BigDecimal("1e30"), 5, 1.5].map { |v| E::Numeric.new.encode(v) } }
t("enc str") { [E::String.new.encode(:a), E::Bytea.new.encode("\xff"), E::Identifier.new.encode(["a", "b"]), E::JSON.new.encode({ a: 1 }), E::Date.new.encode(Date.new(2020, 1, 2))] }
t("enc ts") { x = Time.at(0, 123456789, :nsec).getlocal("+02:00"); [E::TimestampUtc.new.encode(x.dup), E::TimestampWithoutTimeZone.new.encode(x), E::TimestampWithTimeZone.new.encode(x)] }
co = D::Integer.new(oid: 23, name: "int4")
t("coder") { [co.to_h, co.inspect_short, co == co.dup, co.dup.name, D::Array.new(name: "x").to_h, D::TimestampUtc.new(oid: 5).to_h, D::TimestampLocal.new(**D::TimestampUtc.new(oid: 5).to_h).to_h, E::Integer.new.inspect_short] }
t("enc int numeric") { [BigDecimal("5.9"), Rational(3, 2), BigDecimal("-7.5")].map { |v| E::Integer.new.encode(v) } }
t("enc arr quoted") { [E::Array.new(elements_type: E::Boolean.new).encode(["t,f", "NULL", "", true]), E::Array.new(elements_type: E::Integer.new, delimiter: "-").encode([-1, 2])] }
t("enc arr json") { E::Array.new(dimensions: 1, elements_type: E::JSON.new).encode([[1, 2], { a: "b" }, nil]) }
[[[1, 2], 1], [[[1, 2], [3]], 2], [[[1, [2]]], 2], [[1, 2], 2], [[nil], 2], [[], 2], [[[], []], 2], [[], 1], [[1], 0]].each { |a, n| t("enc arr dim #{n} #{a.inspect}") { E::Array.new(dimensions: n).encode(a) } }
["{1}", "{}", "{1", "1", "", "{1}x", "{1} ", " {1}", "{{1},{2}}", "{{1}", "{\"a", "{\"a\\\"}\"}", "[0:1]={a,b}", "[0:1] = {a,b}", "[0:1{a}", "[0:1]{a}", "{a}}"].each { |s| t("dec arr raise #{s}") { D::Array.new(flags: PG::Coder::FORMAT_ERROR_TO_RAISE).decode(s) } }
t("dec arr int raise") { D::Array.new(flags: PG::Coder::FORMAT_ERROR_TO_RAISE, elements_type: D::Integer.new).decode("{1,2") }
class Place < PG::SimpleDecoder
  def decode(value, tuple, field) = [value, tuple, field]
end
t("dec arr place") { D::Array.new(elements_type: Place.new).decode("{a,\"b\",{c},NULL}", 2, 3) }
t("dec arr no place") { D::Array.new(elements_type: Place.new).decode("{a}") }
[E::String, E::Integer, E::Float, E::Numeric, E::Boolean, E::Bytea, E::Identifier, E::JSON, E::Date, E::TimestampUtc, E::TimestampWithoutTimeZone, E::TimestampWithTimeZone, E::Array].each { |k| t("enc nil #{k}") { [k.new.encode(nil)] } }
["{ \"a\" }", "{a\"b\"c}", "{\"NULL\"}", "{\"a\"b}", "{,1}", "{1,,2}", "{a,b", "{{a},b", "{{a}b,c}", "{a{b},c}", "{\"\"}", "{{\"\"},{}}"].each { |s| t("dec arr odd #{s}") { [D::Array.new.decode(s), (D::Array.new(flags: PG::Coder::FORMAT_ERROR_TO_RAISE).decode(s) rescue $!.message)] } }
["", "\"\"", "a.", ".a"].each { |s| t("dec ident #{s}") { D::Identifier.new.decode(s) } }
["{{1}{2}}", "{{1}{2},3}", "{{{1}}{{2}}}", "{{1}{}}"].each { |s| t("dec arr joined #{s}") { D::Array.new.decode(s) } }
["\"a\"x.b", "\"unclosed", "a\"b\"c", "a\"\"b", "\"a\"\"b\"c", "\"a.b", "\"a\".\"", "\"\"\"a\"", "\"a\"\"", "x.\"a.b\".c."].each { |s| t("dec ident odd #{s}") { D::Identifier.new.decode(s) } }
