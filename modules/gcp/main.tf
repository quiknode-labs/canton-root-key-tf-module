resource "google_kms_key_ring" "root" {
  project  = var.project_id
  name     = var.key_ring_name
  location = var.location
}

# ECDSA P-256 in an HSM: the private key never leaves it.
resource "google_kms_crypto_key" "root" {
  name     = var.key_name
  key_ring = google_kms_key_ring.root.id
  purpose  = "ASYMMETRIC_SIGN"

  # How long a destroyed key version can still be restored. Cannot be changed after the key is created.
  destroy_scheduled_duration = var.destroy_scheduled_duration

  version_template {
    algorithm        = "EC_SIGN_P256_SHA256"
    protection_level = "HSM"
  }

  # Losing this key loses the validator identity for good.
  lifecycle {
    prevent_destroy = true
  }
}

data "google_kms_crypto_key_version" "root" {
  crypto_key = google_kms_crypto_key.root.id
}

resource "google_kms_crypto_key_iam_member" "signer" {
  for_each      = toset(var.signers)
  crypto_key_id = google_kms_crypto_key.root.id
  role          = "roles/cloudkms.signerVerifier"
  member        = each.value
}

resource "google_kms_crypto_key_iam_member" "public_key_viewer" {
  for_each      = toset(var.public_key_viewers)
  crypto_key_id = google_kms_crypto_key.root.id
  role          = "roles/cloudkms.publicKeyViewer"
  member        = each.value
}

resource "google_project_iam_audit_config" "kms" {
  count   = var.enable_kms_data_access_logs ? 1 : 0
  project = var.project_id
  service = "cloudkms.googleapis.com"

  audit_log_config {
    log_type = "ADMIN_READ"
  }
  audit_log_config {
    log_type = "DATA_READ"
  }
  audit_log_config {
    log_type = "DATA_WRITE"
  }
}

# prevent_destroy only stops Terraform. Deleting the project would still destroy the key, so a lien blocks that.
data "google_project" "root" {
  count      = var.enable_project_lien ? 1 : 0
  project_id = var.project_id
}

resource "google_resource_manager_lien" "root_key" {
  count        = var.enable_project_lien ? 1 : 0
  parent       = "projects/${data.google_project.root[0].number}"
  restrictions = ["resourcemanager.projects.delete"]
  origin       = "canton-root-namespace-key"
  reason       = "This project holds a Canton root namespace key. Deleting the project destroys the validator identity."
}
