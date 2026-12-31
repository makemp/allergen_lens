D = Steep::Diagnostic

target :lib do
  signature "sig"
  check "lib"
  ignore "lib/allergen_lens/engine.rb" # Rails ships no type signatures

  library "json", "net-http", "open3", "openssl", "socket", "uri", "yaml"

  configure_code_diagnostics(D::Ruby.default)
end
