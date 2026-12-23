require "pg/scram"

module PG
  # SCRAM's 4096 rounds of HMAC take seconds in an interpreter, so OpenSSL
  # runs them. It loads on the first connection that needs it.
  module NativePbkdf2
    def pbkdf2(password, salt, iterations)
      require "openssl"
      OpenSSL::KDF.pbkdf2_hmac(password.b, salt: salt, iterations: iterations, length: 32, hash: "sha256")
    end
  end
  private_constant :NativePbkdf2

  PgSha256.singleton_class.prepend(NativePbkdf2)
end
