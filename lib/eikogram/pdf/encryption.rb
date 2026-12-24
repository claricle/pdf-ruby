# frozen_string_literal: true

require "openssl"
require "digest"

module Eikogram
  module Pdf
    # Encryption layer (s7.6). Security handlers own per-document key
    # derivation and per-object (de)cryption. The Standard handler
    # covers V1..V6 / R2..R6 (RC4 40-bit through AES-256).
    #
    # The Crypt stream filter routes through the active handler; the
    # Serializer accepts an +encrypter+ slot set by the handler.
    module Encryption
      autoload :SecurityHandler, "eikogram/pdf/encryption/security_handler"
      autoload :StandardSecurityHandler, "eikogram/pdf/encryption/standard_security_handler"
      autoload :RC4, "eikogram/pdf/encryption/rc4"
      autoload :AES, "eikogram/pdf/encryption/aes"
      autoload :PasswordVerification, "eikogram/pdf/encryption/password_verification"
      autoload :Identity, "eikogram/pdf/encryption/identity"
      autoload :ValueStrings, "eikogram/pdf/encryption/value_strings"
      autoload :PublicKeySecurityHandler, "eikogram/pdf/encryption/public_key_security_handler"
      autoload :V5Writer, "eikogram/pdf/encryption/v5_writer"

      module_function

      # Look up a registered security-handler subclass by /Filter name.
      def handler_for(filter_name)
        SecurityHandler.lookup(filter_name)
      end

      # Build a security handler for +document+ by inspecting its /Encrypt.
      # Returns nil if the document is not encrypted.
      def handler_for_document(document, **opts)
        SecurityHandler.for(document, decryption_opts: opts)
      end

      # Crypt-filter entries a V4 /Encrypt dict must carry when the
      # cipher is AES-128: absent StmF/StrF default to Identity
      # (s7.6.3.2 Table 21), leaving the ciphertext unreadable.
      V4_AESV2_FILTERS = Ractor.make_shareable(
        {
          CF: { StdCF: { CFM: :AESV2, Length: 16 } },
          StmF: :StdCF,
          StrF: :StdCF,
        }
      )

      def v4_crypt_filters(v)
        v == 4 ? V4_AESV2_FILTERS : {}
      end

      # Objects whose bytes are never encrypted (both write and read
      # directions consult this): the /Encrypt dictionary itself
      # (s7.6.3 — its values carry the password hashes) and
      # cross-reference streams (always cleartext).
      def exempt_object?(document, obj)
        encrypt_oid = (document.trailer || {})[:Encrypt]&.oid
        obj.oid == encrypt_oid ||
          (obj.is_a?(Eikogram::Pdf::Model::Cos::Stream) && obj.value[:Type] == :XRef)
      end
    end
  end
end

# Register built-in handlers after the module is fully defined.
Eikogram::Pdf::Encryption::SecurityHandler.register("Standard", Eikogram::Pdf::Encryption::StandardSecurityHandler)
Eikogram::Pdf::Encryption::SecurityHandler.register("Adobe.PPKLite", Eikogram::Pdf::Encryption::PublicKeySecurityHandler)
