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
    log_type = "DATA_READ"
  }
  audit_log_config {
    log_type = "DATA_WRITE"
  }
}
