provider "aws" {
  region = "us-east-1"
}

module "canton_root_key" {
  source = "../../modules/aws"

  key_administrators = ["arn:aws:iam::111122223333:role/KeyAdmin"]
  signers            = ["arn:aws:iam::111122223333:role/RootKeySigner"]
}

output "key_arn" {
  value = module.canton_root_key.key_arn
}

output "public_key_pem" {
  value = module.canton_root_key.public_key_pem
}
