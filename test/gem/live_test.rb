# PG::Connection and PG::Result against the server script/gem_test starts.
require_relative "support"
require "bigdecimal"

c = PG.connect
adm = PG.connect
t("exec") { r = c.exec("select 1 as a, null b, 'é'::text c, 1.50::numeric(5,2), true union all select 2,'x','','3',false"); [r.values, r.fields, r.ntuples, r.nfields, r.cmd_tuples, r.cmd_status, r.result_status, r.to_a, 5.times.map { |i| [r.ftype(i), r.fmod(i), r.fsize(i), r.fformat(i), r.ftable(i), r.ftablecol(i)] }, r.fnumber("a"), r.error_message, r.error_field(67)] }
t("enc") { r = c.exec("select 'é'::text"); [r.getvalue(0,0).encoding, r.getvalue(0,0).frozen?, r.fields[0].frozen?, r.fields.frozen?, r.getvalue(0,0).equal?(r.getvalue(0,0))] }
r = c.exec("select 1 a, 'x' \"B c\"")
t("oob") { r.getvalue(5, 0) }
t("oob2") { r.getvalue(0, 7) }
t("ftype oob") { r.ftype(9) }
t("fname oob") { r.fname(9) }
t("fnumber") { [r.fnumber("A"), r.fnumber("\"B c\"")] }
t("fnumber bad") { r.fnumber("zz") }
t("fnumber ty") { r.fnumber(1) }
t("[] oob") { r[4] }
t("tuple_values") { r.tuple_values(0) }
t("tuple_values oob") { r.tuple_values(3) }
t("column_values") { r.column_values(1) }
t("column_values oob") { r.column_values(4) }
t("field_values") { r.field_values("a") }
t("field_values bad") { r.field_values("zzz") }
t("field_values case") { x = c.exec("select 1 as a, 2 as \"A\""); [x.field_values("A"), x.field_values(:A), x.field_values("\"A\"")] }
t("each") { r.each { }.equal?(r) }
t("clear") { [r.clear, r.cleared?] }
t("cleared values") { r.values }
t("cleared fields") { r.fields }
t("cleared cmd_tuples") { r.cmd_tuples }
t("cleared result_status") { r.result_status }
t("inspect") { c.exec("select 1").inspect }
t("empty query") { r = c.exec(""); [r.result_status, r.res_status, r.values, r.cmd_status] }
t("command") { r = c.exec("create temp table t1(id serial primary key, a text not null unique, b int check (b > 0))"); [r.result_status, r.values, r.fields, r.cmd_status, r.cmd_tuples] }
t("insert") { r = c.exec("insert into t1(a,b) values ('x',1),('y',2)"); [r.cmd_tuples, r.cmd_status, r.oid_value] }
t("returning") { r = c.exec_params("insert into t1(a,b) values ($1,$2) returning id, a", ["z", 3]); [r.cmd_tuples, r.cmd_status, r.values] }
["insert into t1(a,b) values ('x',1)", "insert into t1(b) values (1)", "insert into t1(a,b) values ('q',-1)", "selec 1", "select * from nope", "select nope", "select 1/0", "select 'x'::int",
 "select 99999999999::int", "drop table nope", "select 1 as aaaaaaaaaaaaaaaaaaaaaaaaaaaaaa, 2 as bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb, 3 as ccccccccccccc, nope, 4 as dddddddddddddddddddddddddddddddddddddddddd, 5 as eeeeeeeeeeeeeeeeee",
 "select 1,\n  2,\n\tnope,\n 3", "select 'éééé', '漢字漢字', nope", "select 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa', nope", "select ", "do $$ begin raise exception 'boom' using detail='d', hint='h', errcode='P0001'; end $$",
 "do $$ begin execute 'selec 1'; end $$", "do $$ begin raise exception 'x' using errcode='99999'; end $$", "select 1; select nope; select 2", "copy t1 to '/nope/x'"].each do |q|
  t("err #{q.inspect[0, 40]}") { c.exec(q) }
end
["select \r\r\rnope", "select 1,\r\n  nope,\r\n 2", "select 1,\n\r nope", "select #{" " * 55}#{"\r" * 5}nope", "select #{" " * 70}nope, #{"x" * 70}", "select '#{"漢" * 40}', nope, '#{"漢" * 40}'"].each_with_index { |q, i| t("err line #{i}") { c.exec(q) } }
[0, 2, 3].each do |v|
  c.set_error_verbosity(v)
  t("verb #{v}") { c.exec("insert into t1(a,b) values ('x',1)") }
  t("verb #{v} pos") { c.exec("select nope").inspect }
end
t("verb prev") { c.set_error_verbosity(1) }
t("verbose msg") { begin; c.exec("select nope"); rescue PG::Error => e; e.result.verbose_error_message(2, 1).sub(/LOCATION.*/, ""); end }
t("err fields") { begin; c.exec("insert into t1(a,b) values ('x',1)"); rescue PG::Error => e; [e.result.result_status, e.result.res_status, e.result.error_message == e.message, %w[S V C M D H P p q W s t c d n R].map { |x| e.result.error_field(x.ord) }, e.connection.equal?(c), e.error == e.message, e.result.cmd_tuples, e.result.ntuples, e.result.values, e.result.fields]; end }
t("sym") { c.exec(:x) }
t("nilsql") { c.exec(nil) }
t("nul") { c.exec("select 1\0") }
t("nul param") { c.exec_params("select $1::text", ["a\0b"]) }
t("params nil") { c.exec_params("select $1::int", nil) }
t("params missing") { c.exec_params("select $1::int", []) }
t("params hash") { c.exec_params("select $1, $2, pg_typeof($1)", [{ value: "5", type: 23 }, { value: "\x00\xff".b, type: 17, format: 1 }]).values }
class Raw < PG::SimpleEncoder
  def encode(value) = value
end
t("nul binary param") { [c.exec_params("select $1::bytea", [{ value: "a\0b", format: 1 }]).values, c.exec_params("select $1::bytea", ["a\0b"], 0, PG::TypeMapByColumn.new([Raw.new(format: 1, oid: 17)])).values] }
t("nul text param") { c.exec("begin"); e = begin; c.exec_params("select $1::text", ["a\0b".b]); rescue ArgumentError, PG::Error => x; x.class; end; [e, c.transaction_status, c.exec("rollback").cmd_status] }
# Fluxpinel has no other encodings.
def encoded(text, encoding)
  text.encode(encoding)
rescue NotImplementedError
  text
end
t("param enc") { [encoded("é", "UTF-16LE"), encoded("é", "ISO-8859-1"), "é".b].map { |x| c.exec_params("select $1::text, $2::bytea", [x, { value: x, format: 1 }]).values } }
t("sql enc") { c.exec(encoded("select 'é'", "UTF-16LE")).values }
t("bin result") { r = c.exec_params("select 5::int4, 'é'::text", [], 1); [r.values, r.getvalue(0, 0).encoding, r.binary_tuples, r.fformat(0)] }
t("prepare") { r = c.prepare("s1", "select $1::int + 1, a from t1 limit $2"); [r.result_status, r.cmd_status] }
t("prepare dup") { c.prepare("s1", "select 1") }
t("exec_prepared") { c.exec_prepared("s1", [1, 2]).values }
t("exec_prepared err") { c.exec_prepared("s1", ["x", 2]) }
t("exec_prepared missing") { c.exec_prepared("nope", []) }
t("describe_prepared") { r = c.describe_prepared("s1"); [r.result_status, r.nparams, r.paramtype(0), r.paramtype(1), r.fields, r.ftype(0), r.values] }
t("describe nodata") { c.prepare("s2", "delete from t1 where id=$1"); r = c.describe_prepared("s2"); [r.result_status, r.nparams, r.fields] }
t("close_prepared") { r = c.close_prepared("s1"); [r.result_status, r.cmd_status] }
t("closed") { c.exec_prepared("s1", [1, 2]) }
t("multi") { r = c.exec("select 1; select 2,3"); r.values }
t("send multi") { c.send_query("select 1; create temp table q(); select 2; selec"); a = []; while x = c.get_result; a << [x.result_status, x.values, x.error_message]; end; a }
t("send multi2") { c.send_query("select 1; select 2; select nope"); a = []; while x = c.get_result; a << [x.result_status, x.values, x.error_message, x.type_map.class]; end; [a, c.get_result] }
t("busy2") { c.send_query("select pg_sleep(0.05)"); begin; c.send_query("select 1"); ensure; $ts = c.transaction_status; end }
t("ts active") { [$ts, c.is_busy, c.block(0.001), c.block, c.is_busy, c.discard_results, c.transaction_status] }
t("get_last_result none") { c.get_last_result }
t("txn") { c.exec("begin"); a = c.transaction_status; begin; c.exec("selec"); rescue PG::Error; end; b = c.transaction_status; e = begin; c.exec("select 1"); rescue PG::Error => x; [x.class, x.message]; end; c.exec("rollback"); [a, b, e, c.transaction_status] }
t("transaction") { c.transaction { |x| x.exec("select 5").getvalue(0, 0) } }
t("transaction err") { c.transaction { raise "x" } }
t("after") { c.transaction_status }
def leave(c) = c.transaction { c.exec("insert into t3 values ('return')"); return :returned }
def t3(c) = [c.transaction_status, c.exec("table t3").values.flatten]
c.exec("create temp table t3(a text)")
t("transaction return") { [leave(c), t3(c)] }
t("transaction break") { [c.transaction { c.exec("insert into t3 values ('break')"); break :broken }, t3(c)] }
t("transaction throw") { [catch(:out) { c.transaction { c.exec("insert into t3 values ('throw')"); throw :out, :thrown } }, t3(c)] }
t("transaction rollback") { [c.transaction { c.exec("insert into t3 values ('rollback')"); raise PG::RollbackTransaction }, t3(c)] }
t("transaction raise") { [(c.transaction { c.exec("insert into t3 values ('raise')"); raise "x" } rescue $!.message), t3(c)] }
t("transaction kill") { Thread.new { c.transaction { c.exec("insert into t3 values ('kill')"); Thread.current.kill } }.join; t3(c) }
t("transaction killed") { ready = Queue.new; x = Thread.new { c.transaction { c.exec("insert into t3 values ('killed')"); ready << 1; sleep } }; ready.pop; x.kill; x.join; t3(c) }
t("transaction in rescue") { begin; raise "x"; rescue; c.transaction { c.exec("insert into t3 values ('rescue')") }; end; t3(c) }
def leave_rescued(c) = begin; raise "x"; rescue; leave(c); end
t("transaction return in rescue") { [leave_rescued(c), t3(c)] }
t("transaction busy") { [(c.transaction { c.send_query("select pg_sleep(5)"); raise "x" } rescue $!.message), t3(c)] }
t("ftablecol system") { r = c.exec("select ctid, tableoid, a from t3"); 3.times.map { |i| r.ftablecol(i) } }
t("discard in txn") { c.exec("begin"); x = c.discard_results; (c.exec("selec") rescue nil); y = c.discard_results; c.exec("rollback"); [x, y] }
t("discard bad map") { c.type_map_for_results = PG::TypeMapByColumn.new([nil]); c.send_query("select 1, 2; select 3, 4"); x = c.discard_results; c.type_map_for_results = PG::TypeMapAllStrings.new; [x, c.transaction_status, c.exec("select 1").values] }
t("exec_prepared nil") { c.prepare("s8", "select 8"); [c.exec_prepared("s8", nil).values, c.exec_prepared("s8").values] }
t("by class result") { c.exec("select 1").map_types!(PG::TypeMapByClass.new).values }
%i[error_message error_field verbose_error_message check].each { |m| t("cleared #{m}") { r = c.exec("select 1"); r.clear; r.public_send(m, *{ error_field: [67], verbose_error_message: [1, 1] }[m]) } }
%i[error_message check].each { |m| t("cleared error #{m}") { r = begin; c.exec("selec"); rescue PG::Error => e; e.result; end; r.clear; r.public_send(m) } }
t("block exec") { c.exec("select 7") { |x| x.getvalue(0, 0) } }
t("notice") { a = []; pr = c.set_notice_receiver { |n| a << [n.result_status, n.error_field(77), n.error_message, n.class] }; c.exec("do $$ begin raise notice 'hi'; raise warning 'w' using detail='dd'; end $$"); [pr, a] }
t("notice proc") { a = []; c.set_notice_receiver; c.set_notice_processor { |n| a << n }; c.exec("do $$ begin raise notice 'hi'; end $$; drop table if exists nonesuch"); c.set_notice_processor; a }
t("notice check") { a = nil; c.set_notice_receiver { |n| a = begin; n.check; rescue => e; [e.class, e.message]; end }; c.exec("do $$ begin raise warning 'w'; end $$"); c.set_notice_receiver; a }
t("listen") { c.exec("listen foo"); adm.exec("notify foo, 'bar'"); x = nil; [c.wait_for_notify(2) { |*a| x = [a[0], a[1] == adm.backend_pid, a[2]] }, x, c.notifies, c.wait_for_notify(0.01)] }
t("param status") { [c.parameter_status("TimeZone").class, c.parameter_status("nope"), c.parameter_status("client_encoding"), c.parameter_status("server_version") == c.exec("show server_version").getvalue(0, 0)] }
t("param status sym") { c.parameter_status(:TimeZone) }
t("get enc") { [c.get_client_encoding, c.internal_encoding, c.external_encoding] }
t("set enc") { [c.set_client_encoding("unicode"), c.set_client_encoding("utf8")] }
["it's", "a\\b", "é'", ""].each { |s| t("esc #{s}") { [PG::Connection.escape(s), c.escape(s), c.escape_literal(s), c.escape_identifier(s), PG::Connection.quote_ident(s), PG::Connection.escape_bytea(s), c.escape_bytea(s)] } }
t("esc inval") { c.escape("a\xff") }
t("esc inval2") { c.escape("a\xc3") }
t("esc sym") { c.escape(:a) }
t("esc nul") { c.escape("a\0b") }
t("esc enc") { [c.escape("é").encoding, c.escape_bytea("\xff\x00".b), c.escape_bytea("\xff").encoding, PG::Connection.escape_bytea("\xff\x00'\\a".b)] }
Str = Struct.new(:to_str)
t("to_str") { x = Str.new("a'\\b"); [PG::Connection.escape(x), c.escape(x), c.escape_literal(x), c.escape_identifier(x), PG::Connection.quote_ident(x), PG::Connection.quote_ident([x])] }
t("to_str sql") { x = Str.new("select 1"); [c.exec(x).values, c.exec_params(x, []).values, c.prepare(Str.new("s9"), x).cmd_status, c.exec_prepared(Str.new("s9")).values, c.close_prepared(Str.new("s9")).cmd_status] }
t("to_str enc") { c.set_client_encoding(Str.new("utf8")) }
t("to_str bytea") { c.escape_bytea(Str.new("a")) }
t("to_str unesc") { PG::Connection.unescape_bytea(Str.new("a")) }
t("unesc ty") { PG::Connection.unescape_bytea(:a) }
t("unesc nil") { PG::Connection.unescape_bytea(nil) }
t("unesc nul") { PG::Connection.unescape_bytea("a\0b") }
["a\xff", "a\xff".b, "a\xc3".b, "é".b, "é".b + "'\\"].each { |x| %i[escape_string escape_literal escape_identifier].each { |m| t("#{m} #{x.inspect} #{x.encoding}") { y = c.public_send(m, x); [y, y.encoding] } } }
t("to_str sql enc") { c.exec(Str.new(encoded("select 'é'", "ISO-8859-1"))).values }
t("ident") { [PG::Connection.quote_ident(["a", "b\"c"]), PG::Connection.quote_ident("é").encoding] }
t("ident sym") { PG::Connection.quote_ident(:a) }
t("ident nul") { PG::Connection.quote_ident("a\0") }
t("std off") { c.exec("set standard_conforming_strings=off"); x = [c.escape("a\\'"), PG::Connection.escape("a\\"), c.escape_bytea("\xff\\"), PG::Connection.escape_bytea("\xff\\")]; c.exec("set standard_conforming_strings=on"); x + [PG::Connection.escape("a\\"), PG::Connection.escape_bytea("\xff\\")] }
["\\x00ff41", "abc", "a\\\\b\\000\\377", "\\x0", "\\xzz", "", "\\x 41 42", "a\\"].each { |s| t("unesc #{s.inspect}") { x = PG::Connection.unescape_bytea(s); [x, x.encoding] } }
["\\x41\xff", "\\x4\xff1", "a\xff"].each { |x| t("unesc bad #{x.inspect}") { [PG::Connection.unescape_bytea(x)] } }
D = PG::TextDecoder; E = PG::TextEncoder
co = D::Integer.new(oid: 23, name: "int4")
m = PG::TypeMapByOid.new
m.add_coder(co); m.add_coder(D::Boolean.new(oid: 16))
t("by oid") { r = c.exec("select 1, true, 'x', null::int"); [r.map_types!(m).values, r.getvalue(0, 0), r.to_a, m.coders.size, r.type_map.class] }
t("by oid conn") { c.type_map_for_results = m; c.exec("select 1, 2::int8").values }
t("default") { m2 = PG::TypeMapByOid.new; m2.default_type_map = m; m2.add_coder(D::Bytea.new(oid: 17)); c.exec("select 1, '\\x41'::bytea, 'x'").map_types!(m2).values }
t("bad tm") { c.type_map_for_results = 5 }
t("rm") { [m.rm_coder(0, 16).class, m.coders.size] }
c.type_map_for_results = PG::TypeMapAllStrings.new
q = PG::TypeMapByClass.new; q[Integer] = E::Integer.new(oid: 20); q[TrueClass] = E::Boolean.new; q[Comparable] = E::String.new
t("by class") { c.type_map_for_queries = q; c.exec_params("select $1, $2::bool, $3::text, pg_typeof($1), $4::text", [5, true, "s", nil]).values }
t("by col") { r = c.exec("select 1,2"); r.map_types!(PG::TypeMapByColumn.new([co, nil])).values }
t("by col bad") { r = c.exec("select 1,2"); r.map_types!(PG::TypeMapByColumn.new([co])).values }
t("by col bad empty") { r = c.exec("select 1,2 where false"); r.map_types!(PG::TypeMapByColumn.new([co])).values }
t("by col bad kept") { r = c.exec("select 1,null"); r.map_types!(PG::TypeMapByColumn.new([co, nil])); (r.type_map = PG::TypeMapByColumn.new([co])) rescue nil; [r.type_map.coders.size, r.values] }
t("by col bad default") { r = c.exec("select 1,2"); r.map_types!(PG::TypeMapByColumn.new([co, nil]).with_default_type_map(PG::TypeMapByColumn.new([co]))).values }
t("by col bad conn") { c.type_map_for_results = PG::TypeMapByColumn.new([co]); c.exec("select 1,2") }
t("by col bad conn err") { c.discard_results; c.exec("selec") }
c.type_map_for_results = PG::TypeMapAllStrings.new
c.discard_results
js = PG::TypeMapByColumn.new([E::JSON.new])
[PG::TypeMapByColumn.new([nil]), PG::TypeMapByClass.new, PG::TypeMapByOid.new].each { |x| t("param default #{x.class}") { c.exec_params("select $1::text", [{ a: 1 }], 0, x.with_default_type_map(js)).values } }
t("param default bad") { c.exec_params("select $1, $2", [1, 2], 0, PG::TypeMapByColumn.new([nil, nil]).with_default_type_map(js)) }
c.type_map_for_queries = PG::TypeMapAllStrings.new
t("copy in") { c.exec("copy t1(a,b) from stdin"); c.put_copy_data("c1\t5\n"); c.put_copy_data("c2\t6\n"); c.put_copy_end; r = c.get_last_result; [r.cmd_status, c.exec("select count(*) from t1").values] }
t("copy fail") { c.exec("copy t1(a,b) from stdin"); c.put_copy_end("no"); c.get_last_result }
t("copy out") { c.exec("copy (select 1 union select 2) to stdout"); a = []; while x = c.get_copy_data; a << x; end; r = c.get_last_result; [a, r.cmd_status] }
t("copy out enc") { ["text", "binary"].map { |x| c.exec("copy (select 'é'::text) to stdout (format #{x})"); a = []; while d = c.get_copy_data; a << [d, d.encoding]; end; c.get_last_result; a } }
t("copy_data in") { [c.copy_data("copy t3 from stdin") { |r| c.put_copy_data("copied\n"); r.result_status }.cmd_status, c.exec("select count(*) from t3 where a = 'copied'").values] }
t("copy_data in raise") { c.copy_data("copy t3 from stdin") { c.put_copy_data("lost\n"); raise "x" } }
t("copy_data in raised") { [c.transaction_status, c.exec("select count(*) from t3 where a = 'lost'").values] }
t("copy_data in bad") { c.copy_data("copy t1(a, b) from stdin") { c.put_copy_data("x\ty\n") } }
t("copy_data in other") { c.copy_data("copy t3 from stdin") { c.exec("select 1") } }
t("copy_data out") { a = []; r = c.copy_data("copy (select 1 union select 2) to stdout") { while x = c.get_copy_data; a << x; end }; [r.cmd_status, a] }
t("copy_data out part") { c.copy_data("copy (select 1 union select 2) to stdout") { c.get_copy_data } }
t("copy_data out other") { c.copy_data("copy (select 1 union select 2) to stdout") { c.exec("select 1") } }
t("copy_data out raise") { c.copy_data("copy (select generate_series(1, 100000)) to stdout") { c.get_copy_data; raise "x" } }
t("copy_data none") { c.copy_data("select 1") { } }
t("copy_data after") { [c.transaction_status, c.exec("select 1").values] }
t("copy abandon") { c.exec("copy t1(a,b) from stdin"); c.exec("select 1").values }
t("copy abandon2") { c.exec("copy (select 1) to stdout"); c.exec("select 1").values }
t("copy ext") { c.exec_params("copy t1(a,b) from stdin", []); c.put_copy_data("c3\t5\n"); c.put_copy_end; [c.get_last_result.cmd_status, c.exec("select 1").values] }
t("copy status") { r = c.exec("copy t1(a,b) from stdin"); x = [r.result_status, c.transaction_status, r.nfields]; c.put_copy_end; c.get_last_result; x }
t("cancel") { c.send_query("select pg_sleep(5)"); sleep 0.05; x = c.cancel; [x, (begin; c.get_last_result; rescue PG::Error => e; [e.class, e.message]; end)] }
t("cancel idle") { [c.cancel, c.exec("select 1").values] }
t("big") { r = c.exec("select g, repeat('x', 1000) from generate_series(1,5000) g"); [r.ntuples, r.getvalue(4999, 0), r.getvalue(3333, 1).size] }
t("big out") { x = "y" * 3_000_000; c.exec_params("select length($1), $1", [x]).values.then { |v| [v[0][0], v[0][1] == x] } }
t("status") { [c.status, c.finished?, c.host == ENV["PGHOST"], c.port, c.db, c.user, c.pass, c.options, c.error_message, c.protocol_version] }
t("reset") { pid = c.backend_pid; r = c.reset; [r.equal?(c), pid != c.backend_pid, c.exec("select 1").values, c.status] }
t("env") { pg = ENV["PGHOST"]; ENV["PGHOST"] = "/nonexist"; begin; c.send_query("select pg_sleep(5)"); sleep 0.05; x = c.cancel; e = begin; c.get_last_result; rescue PG::Error => y; y.class; end; [x, e, c.reset.exec("select 1").values, c.host == pg]; ensure; ENV["PGHOST"] = pg; end }
t("five args") { x = PG.connect(ENV["PGHOST"], ENV["PGPORT"].to_i, "-c TimeZone=Asia/Tokyo", nil, "postgres"); [x.db, x.parameter_status("TimeZone")] }
t("five args hash") { x = PG.connect(ENV["PGHOST"], ENV["PGPORT"].to_i, nil, nil, "nope", { dbname: "postgres" }); [x.db, x.options] }
t("env later") { x = PG.connect; old = x.host; ENV["PGHOSTADDR"] = "127.0.0.1"; ENV["PGAPPNAME"] = "later"; begin; [x.host == old, x.conninfo_hash.values_at(:hostaddr, :application_name), x.reset.exec("show application_name").values == [["later"]]]; ensure; ENV.delete("PGHOSTADDR"); ENV.delete("PGAPPNAME"); end }
t("settings kept") { name = +"postgres"; x = PG.connect(dbname: name, options: +"-c TimeZone=UTC"); name.replace("template1"); [:db, :host, :user, :pass, :options].each { |m| x.public_send(m).replace("nope") }; x.conninfo.each { |h| h[:val]&.replace("nope") }; PG::Connection.conndefaults.each { |h| h[:val].replace("nope") if h[:val] && !h[:val].frozen? }; [x.db, x.options, x.reset.exec("select current_database()").values, PG::Connection.conndefaults_hash[:port]] }
# lost connections
def kill(adm, c) = adm.exec("select pg_terminate_backend(#{c.backend_pid})") && sleep(0.1)
kill(adm, c)
t("dead exec") { c.exec("select 1") }
t("dead exec2") { c.exec("select 1") }
t("dead send") { c.send_query("select 1") }
t("dead flush") { c.flush }
t("dead get_result") { c.get_result }
t("dead discard") { c.discard_results }
t("dead sv") { c.server_version }
t("dead ps") { c.parameter_status("TimeZone").class }
t("dead esc") { c.escape("a'") }
t("dead sock") { c.socket_io.class }
t("dead cancel") { c.cancel.class }
t("dead reset") { c.reset; c.exec("select 2").values }
c.set_notice_receiver { |n| puts "NOTICE #{n.error_message.inspect}" }
kill(adm, c)
t("idle consume") { c.socket_io.wait_readable(1); [c.consume_input, c.get_result, c.status] }
t("idle consume2") { c.consume_input }
t("idle status") { c.status }
t("idle send") { c.send_query("select 1") }
t("idle get") { c.get_result }
c.reset
kill(adm, c)
t("async") { c.discard_results }
t("async status") { c.status }
t("async send") { c.send_query("select 1") }
t("async results") { a = []; begin; while x = c.get_result; a << [x.result_status, x.error_message, x.error_field(67)]; end; rescue PG::Error => e; a << [e.class, e.message]; end; a }
t("async after") { [c.status, c.error_message] }
c.reset
c.send_query("select pg_sleep(1)"); kill(adm, c)
t("mid results") { a = []; 2.times { begin; x = c.get_result; a << (x && [x.result_status, x.error_message, x.error_field(67)]); rescue PG::Error => e; a << [e.class, e.message]; end }; a }
[:get_copy_data, :discard_results].each do |m|
  c.reset
  c.exec("copy (select repeat('x', 1000) from generate_series(1, 200000)) to stdout")
  kill(adm, c)
  t("mid copy #{m}") { m == :get_copy_data ? (nil while c.get_copy_data) : c.discard_results }
  t("mid copy after") { [c.status, 2.times.map { x = c.get_result; x && [x.result_status, x.error_message] }] }
end
[false, true].each do |seen|
  c.reset
  c.exec("copy t4 from stdin") rescue c.exec("create temp table t4(a text)") && c.exec("copy t4 from stdin")
  kill(adm, c)
  2.times { c.consume_input rescue nil } if seen
  2.times { |i| t("copy in lost #{seen} #{i}") { c.put_copy_data("a\n") } }
  t("copy in lost #{seen} end") { c.put_copy_end }
  t("copy in lost #{seen} result") { r = c.get_result; r && [r.result_status, r.error_message] }
  t("copy in lost #{seen} after") { [c.status, (c.get_result rescue $!.class)] }
end
t("finish") { c.finish }
t("finished?") { c.finished? }
%i[status transaction_status server_version backend_pid socket_io finish get_result discard_results error_message host is_busy consume_input flush].each { |x| t("fin #{x}") { c.send(x) } }
t("fin exec") { c.exec("select 1") }
t("fin esc") { c.escape("a") }
t("fin esc literal") { c.escape_literal("a") }
t("fin esc ident") { c.escape_identifier("a") }
t("fin copy") { c.put_copy_data("a") }
t("fin ps") { c.parameter_status("a") }
t("fin send") { c.send_query("select 1") }
t("fin inspect") { c.inspect }
t("fin cancel") { c.cancel }
t("fin reset") { [c.reset.equal?(c), c.finished?, c.exec("select 4").values] }
t("conn nodb") { PG.connect(dbname: "nope_db") }
t("conn nouser") { PG.connect(user: "nope_user") }
t("conn nosock") { PG.connect(host: "/nonexist", port: 5) }
t("conn noport") { PG.connect(host: "127.0.0.1", port: 1) }
t("conn block") { PG.connect { |x| x.exec("select 3").getvalue(0, 0) } }
t("conn opts") { x = PG.connect(options: "-c TimeZone=Asia/Tokyo", application_name: "zz"); [x.parameter_status("TimeZone"), x.exec("show application_name").values] }
t("defaults") { h = PG::Connection.conndefaults_hash; [h.keys - [:oauth_ca_file], h[:host] == ENV["PGHOST"], h[:port], h[:dbname], h[:user]] }
t("parse") { PG::Connection.conninfo_parse("host=a port=5").select { |h| h[:val] }.map { |h| [h[:keyword], h[:val]] } }
