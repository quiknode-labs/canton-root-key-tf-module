variable "project_id" {
  description = "GCP project that holds the root key. Use a dedicated project with very few administrators."
  type        = string
}

variable "location" {
  description = "Cloud KMS location (region or multi-region) with HSM support, e.g. us-central1 or us."
  type        = string
}

variable "key_ring_name" {
  description = "Key ring name. Key ring names can never be deleted or reused in a project."
  type        = string
}

variable "key_name" {
  description = "Root key name."
  type        = string
  default     = "canton-root-namespace-key"
}

variable "signers" {
  description = "Principals allowed to sign with the root key (roles/cloudkms.signerVerifier), e.g. [\"user:alice@example.com\"]. Keep this list as short as possible."
  type        = list(string)
}

variable "public_key_viewers" {
  description = "Principals allowed only to read the public key (roles/cloudkms.publicKeyViewer)."
  type        = list(string)
  default     = []
}

variable "enable_kms_data_access_logs" {
  description = "Turn on Cloud KMS data-access audit logs (records every sign and its caller). Set false if the project already manages its audit config: it is authoritative per service."
  type        = bool
  default     = true
}

variable "destroy_scheduled_duration" {
  description = "How long a destroyed key version can still be restored, in seconds with an \"s\" suffix. Cannot be changed after the key is created."
  type        = string
  default     = "2592000s" # 30 days
}

variable "enable_project_lien" {
  description = "Place a lien on the project so it cannot be deleted while it holds the root key. Needs roles/resourcemanager.lienModifier for the principal running terraform apply."
  type        = bool
  default     = false
}
