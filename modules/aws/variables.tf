variable "alias" {
  description = "KMS alias for the root key, without the alias/ prefix."
  type        = string
  default     = "canton-root-namespace-key"
}

variable "key_administrators" {
  description = "IAM ARNs that manage the key policy and lifecycle. They cannot sign. Must include the principal running terraform apply."
  type        = list(string)
}

variable "signers" {
  description = "IAM ARNs allowed to sign with the root key. Keep this list as short as possible."
  type        = list(string)
}

variable "public_key_viewers" {
  description = "IAM ARNs allowed only to read the public key."
  type        = list(string)
  default     = []
}

variable "deletion_window_in_days" {
  description = "Waiting period (7-30 days) before a scheduled deletion takes effect."
  type        = number
  default     = 30
}

variable "tags" {
  description = "Tags for the key."
  type        = map(string)
  default     = {}
}
