# No account-root "Enable IAM policies" statement: only the principals listed here can use or manage the key.
# Administrators get no kms:Sign and no kms:CreateGrant.
data "aws_iam_policy_document" "root_key" {
  statement {
    sid = "KeyAdministration"
    principals {
      type        = "AWS"
      identifiers = var.key_administrators
    }
    actions = [
      "kms:CancelKeyDeletion",
      "kms:CreateAlias",
      "kms:DeleteAlias",
      "kms:Describe*",
      "kms:Disable*",
      "kms:Enable*",
      "kms:Get*",
      "kms:List*",
      "kms:Put*",
      "kms:Revoke*",
      "kms:ScheduleKeyDeletion",
      "kms:TagResource",
      "kms:UntagResource",
      "kms:Update*",
    ]
    resources = ["*"]
  }

  statement {
    sid = "Sign"
    principals {
      type        = "AWS"
      identifiers = var.signers
    }
    actions   = ["kms:Sign", "kms:Verify", "kms:GetPublicKey", "kms:DescribeKey"]
    resources = ["*"]
  }

  dynamic "statement" {
    for_each = length(var.public_key_viewers) > 0 ? [1] : []
    content {
      sid = "ReadPublicKey"
      principals {
        type        = "AWS"
        identifiers = var.public_key_viewers
      }
      actions   = ["kms:GetPublicKey", "kms:DescribeKey"]
      resources = ["*"]
    }
  }
}

# ECDSA P-256 in AWS KMS HSMs: the private key never leaves them.
resource "aws_kms_key" "root" {
  description              = "Canton validator root namespace key"
  customer_master_key_spec = "ECC_NIST_P256"
  key_usage                = "SIGN_VERIFY"
  deletion_window_in_days  = var.deletion_window_in_days
  policy                   = data.aws_iam_policy_document.root_key.json
  tags                     = var.tags

  # Losing this key loses the validator identity for good.
  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_kms_alias" "root" {
  name          = "alias/${var.alias}"
  target_key_id = aws_kms_key.root.key_id
}

data "aws_kms_public_key" "root" {
  key_id = aws_kms_key.root.arn
}
