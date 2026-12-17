output "key_version" {
  description = "Full resource name of the key version to sign with."
  value       = data.google_kms_crypto_key_version.root.name
}

output "public_key_pem" {
  description = "Root public key (PEM). Convert to DER for prepare-cert.sh."
  value       = data.google_kms_crypto_key_version.root.public_key[0].pem
}
