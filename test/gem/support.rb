# Prints what each block gives or raises, so the same file runs on the pg
# gem and on this package and the two outputs compare.
require "pg"

ENV["TZ"] = "<-06>6"
$stdout.sync = true
$stdout.set_encoding("UTF-8")

def t(label)
  value = begin
    yield
  rescue Exception => e
    "#{e.class}: #{e.message.inspect}#{" result=#{e.result.class}" if e.is_a?(PG::Error)}"
  end
  text = value.is_a?(String) ? value.dup.force_encoding("UTF-8").scrub("?") : value.inspect
  text = text.gsub(ENV["PGHOST"], "HOST") if ENV["PGHOST"]
  puts "#{label}: #{text.gsub(/pg_temp_\d+/, "pg_temp").gsub(/0x\h+/, "0x").gsub(/(?<=pid=)\d+/, "").gsub(/(?<=LOCATION:  )\w+, [\w.]+:\d+/, "FUNCTION, FILE:LINE")}"
end
