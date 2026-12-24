# Startup against a server that sends what a real one wouldn't. Each case is
# the messages sent in answer to the startup packet and to each reply.
require_relative "support"

PORT = 5999
SERVER = UNIXServer.new("#{ENV["PGHOST"]}/.s.PGSQL.#{PORT}")

def message(kind, body) = kind.b << [body.bytesize + 4].pack("N") << body.b
def auth(code, data = "") = message("R", [code].pack("N") << data.b)

# Runs the block with each session answering one connection in turn. It gets
# what the client sent after the startup packets.
def serve(*sessions)
  sent = []
  server = Thread.new do
    sessions.each do |steps|
      socket = SERVER.accept
      socket.readpartial(8192)
      steps.each_with_index do |step, i|
        reply = i > 0 ? socket.readpartial(8192) : ""
        sent << reply if i > 0
        socket.write(step.respond_to?(:call) ? step.call(reply) : step)
      end
      socket.read
    rescue EOFError, SystemCallError
      nil
    ensure
      socket&.close
    end
  end
  yield sent
ensure
  server&.kill
  server&.join
end

def attempt(*steps, password: "pw")
  serve(steps) do
    conn = PG.connect(port: PORT, password: password, connect_timeout: 5)
    status = conn.status
    conn.finish
    status
  end
end

OK = auth(0)
READY = message("Z", "I")
KEY = message("K", [1, 2].pack("NN"))
NOTICE = message("N", "SNOTICE\0C00000\0Mhi\0\0")
SETTING = message("S", "server_version\0" + "18.0\0")
SCRAM = auth(10, "SCRAM-SHA-256\0\0")
def first(reply, salt: "c2FsdA==", rounds: "1", nonce: reply[/r=(.*)/, 1] + "x") = auth(11, "r=#{nonce},s=#{salt},i=#{rounds}")

t("ok") { attempt(OK + SETTING + KEY + READY) }
t("notice after ok") { attempt(OK + NOTICE.sub("hi", "yo") + READY) }
{ "N" => NOTICE, "S" => SETTING, "K" => KEY, "Z" => READY, "T" => message("T", "\0\0") }.each { |k, m| t("#{k} first") { attempt(m + OK + READY) } }
t("ok twice") { attempt(OK + OK + READY) }
t("scram after ok") { attempt(OK + SCRAM) }
t("scram twice") { attempt(SCRAM, SCRAM) }
t("scram none") { attempt(auth(10, "OTHER\0\0")) }
t("scram plus") { attempt(auth(10, "SCRAM-SHA-256-PLUS\0SCRAM-SHA-256\0\0")) }
t("scram continue first") { attempt(auth(11, "r=a,s=b,i=1")) }
t("scram final first") { attempt(auth(12, "v=abc")) }
t("scram wrong signature") { attempt(SCRAM, ->(r) { first(r) }, auth(12, "v=#{["x" * 32].pack("m0")}")) }
["0", "-1", "abc", "2147483648", "99999999999999999999", "1x", ""].each { |n| t("scram rounds #{n}") { attempt(SCRAM, ->(r) { first(r, rounds: n) }) } }
t("no password") { attempt(SCRAM, password: "") }
t("ping no password") { serve([SCRAM]) { PG::Connection.ping(port: PORT) } }
t("ping refused") { serve([message("E", "SFATAL\0C57P03\0Mstarting\0\0")]) { PG::Connection.ping(port: PORT) } }
t("ping bad string") { PG::Connection.ping("bogus=1") rescue $!.class }
t("ping bad hash") { PG::Connection.ping(bogus: 1) }
[{ port: "abc" }, "port=abc", { port: 0 }, { port: 70000 }, { sslmode: "nope" }, { port: "abc", sslmode: "nope" }, { hostaddr: "nope" }].each { |x| t("ping bad #{x}") { PG::Connection.ping(x) } }
t("ping none") { PG::Connection.ping(port: 5998) }
t("password later") do
  serve([OK + READY], [auth(3), OK + READY]) do |sent|
    conn = PG.connect(port: PORT)
    ENV["PGPASSWORD"] = "later"
    before = [conn.pass, conn.conninfo_hash[:password]]
    conn.reset
    [before, sent, conn.pass]
  ensure
    ENV.delete("PGPASSWORD")
  end
end
