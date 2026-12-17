output "key_arn" {
  description = "ARN of the root key, to sign with."
  value       = aws_kms_key.root.arn
}

output "public_key_pem" {
  description = "Root public key (PEM). Convert to DER for prepare-cert.sh."
  value       = data.aws_kms_public_key.root.public_key_pem
}
