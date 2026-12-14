# Encryption keys are derived from secret_key_base, so there is nothing extra to configure.
# If secret_key_base changes, stored Meta tokens become unreadable: reconnect Instagram to replace them.
encryption = Rails.application.config.active_record.encryption
derive_key = ->(name) { Rails.application.key_generator.generate_key("active_record_encryption/#{name}", 32).unpack1("H*") }

encryption.primary_key = derive_key.call("primary_key")
encryption.key_derivation_salt = derive_key.call("key_derivation_salt")
# Lets the app keep reading plaintext tokens between deploying this code and running the migration.
encryption.support_unencrypted_data = true
