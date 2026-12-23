# The pg gem's API (PG::Connection, PG::Result, the coders and type maps)
# on this package's protocol code, for libraries written against the gem,
# such as Active Record's PostgreSQL adapter.
#
# For CRuby, Fluxpinel and programs compiled by Spinel. pg.rb doesn't load it.
require "socket"
require "pg/wire"
require "pg/conninfo"
require "pg/gem/constants"
require "pg/gem/errors"
require "pg/gem/escape"
require "pg/gem/coder"
require "pg/gem/text_encoder"
require "pg/gem/text_decoder"
require "pg/gem/type_map"
require "pg/gem/result"
require "pg/gem/connection"

module PG
  # The pg gem release whose API this follows, for callers that check it.
  VERSION = "1.6.0"

  # The libpq release this client follows.
  def self.library_version
    180000
  end

  def self.connect(...)
    Connection.new(...)
  end

  def self.isthreadsafe
    true
  end

  class << self
    alias is_threadsafe? isthreadsafe
    alias threadsafe? isthreadsafe
  end
end
