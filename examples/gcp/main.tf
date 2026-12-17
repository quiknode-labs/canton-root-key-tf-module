provider "google" {
  project = "my-root-key-project"
}

module "canton_root_key" {
  source = "../../modules/gcp"

  project_id    = "my-root-key-project"
  location      = "us-central1"
  key_ring_name = "canton-root-key"
  signers       = ["user:signer@example.com"]
}

output "key_version" {
  value = module.canton_root_key.key_version
}

output "public_key_pem" {
  value = module.canton_root_key.public_key_pem
}
