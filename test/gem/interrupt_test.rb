# Commands cut short while they are written, through a proxy that can stop
# reading. What was left unsent goes out before the next command.
require_relative "support"
require "timeout"

PORT = 5998
PROXY = UNIXServer.new("#{ENV["PGHOST"]}/.s.PGSQL.#{PORT}")
BIG = "x" * 8_000_000
$stalled = nil

def relay(from, to, gate)
  loop do
    data = from.readpartial(65536)
    sleep 0.01 while gate && $stalled == from
    to.write(data)
  end
rescue EOFError, SystemCallError, IOError
  [from, to].each { |socket| socket.close rescue nil }
end

Thread.new do
  Thread.report_on_exception = false
  loop do
    client = PROXY.accept
    server = UNIXSocket.new("#{ENV["PGHOST"]}/.s.PGSQL.#{ENV["PGPORT"]}")
    $client = client
    Thread.new { relay(client, server, true) }
    Thread.new { relay(server, client, false) }
  end
end

# The block, given a connection whose data the proxy holds back until
# `stalled` is over.
def stalled
  conn = PG.connect(port: PORT)
  proxied = $client
  conn.exec("select 1")
  $stalled = proxied
  result = yield conn
  conn.finished? ? result : [result, conn.status, conn.transaction_status]
ensure
  $stalled = nil
  conn&.finish unless conn&.finished?
end

def cut(resume: true)
  Timeout.timeout(0.3) { yield }
rescue Timeout::Error
  $stalled = nil if resume
end

def hold(seconds)
  $stalled = $client
  Thread.new { sleep seconds; $stalled = nil }
end

def soon = Timeout.timeout(20) { yield }

t("exec") { stalled { |c| cut { c.exec_params("select length($1)", [BIG]) }; soon { c.exec("select 2").values } } }
t("exec killed") { stalled { |c| x = Thread.new { c.exec_params("select length($1)", [BIG]) }; x.join(0.3); x.kill; x.join; $stalled = nil; soon { c.exec("select 2").values } } }
t("result") { stalled { |c| cut { c.send_query("select length('#{BIG}')"); c.get_result }; soon { [c.get_result.values, c.get_result] } } }
t("block") { stalled { |c| cut { c.send_query("select length('#{BIG}')"); c.get_result }; soon { [c.block, c.is_busy, c.get_result.values] } } }
t("copy") { stalled { |c| $stalled = nil; c.exec("create temp table big(a text)"); c.exec("copy big from stdin"); $stalled = $client; cut { c.put_copy_data("#{BIG}\n"); c.put_copy_end }; soon { c.put_copy_end rescue nil; nil while c.get_result; c.exec("select sum(length(a)) from big").values } } }
t("transaction") { stalled { |c| $stalled = nil; cut { c.transaction { hold(0.5); c.exec_params("select length($1)", [BIG]) } }; soon { c.exec("select 2").values } } }
t("finish") { stalled { |c| cut(resume: false) { c.exec_params("select length($1)", [BIG]) }; soon { c.finish }; c.finished? } }
t("reset") { stalled { |c| cut(resume: false) { c.exec_params("select length($1)", [BIG]) }; soon { c.reset.exec("select 3").values } } }
