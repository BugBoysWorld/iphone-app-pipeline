#!/usr/bin/env ruby
# Checks that an App Store Connect API key works by making one read-only request.
# Usage: verify-asc-key.rb KEY_ID ISSUER_ID /path/to/AuthKey_KEYID.p8
# Exit codes: 0 = key works, 1 = rejected or error, 2 = bad arguments.

require "openssl"
require "json"
require "base64"
require "net/http"
require "uri"

key_id, issuer_id, p8_path = ARGV
unless key_id && issuer_id && p8_path && File.file?(p8_path)
  warn "usage: verify-asc-key.rb KEY_ID ISSUER_ID /path/to/AuthKey.p8"
  exit 2
end

def b64url(str)
  Base64.urlsafe_encode64(str, padding: false)
end

begin
  key = OpenSSL::PKey::EC.new(File.read(p8_path))
rescue StandardError => e
  puts "Can't read the .p8 key: #{e.message}"
  exit 1
end

now = Time.now.to_i
header = { alg: "ES256", kid: key_id, typ: "JWT" }
claims = { iss: issuer_id, iat: now, exp: now + 600, aud: "appstoreconnect-v1" }
signing_input = "#{b64url(header.to_json)}.#{b64url(claims.to_json)}"

# OpenSSL returns a DER signature; a JWT needs the raw 64-byte r||s form.
der = key.sign(OpenSSL::Digest.new("SHA256"), signing_input)
r, s = OpenSSL::ASN1.decode(der).value.map { |n| n.value.to_s(2).rjust(32, "\x00".b) }
token = "#{signing_input}.#{b64url(r + s)}"

uri = URI("https://api.appstoreconnect.apple.com/v1/apps?limit=200&fields[apps]=bundleId")
req = Net::HTTP::Get.new(uri)
req["Authorization"] = "Bearer #{token}"

begin
  res = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 15, read_timeout: 30) { |h| h.request(req) }
rescue StandardError => e
  puts "Couldn't reach App Store Connect: #{e.message}"
  exit 1
end

case res.code.to_i
when 200
  count = JSON.parse(res.body).fetch("data", []).length
  puts "API key works (#{count} app#{count == 1 ? '' : 's'} on the account)"
  exit 0
when 401
  puts "Apple rejected the key (401). Check the Key ID, the Issuer ID and that the .p8 file belongs to this key."
when 403
  puts "Apple accepted the key but refused access (403). Make a new key with the Admin role."
else
  puts "Unexpected reply from Apple (HTTP #{res.code})."
end
exit 1
