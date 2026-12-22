# Canton validator root namespace key in a cloud KMS

Terraform modules to create the **root namespace key** of a Canton validator in your own cloud KMS, and
the commands to sign the two certificates your validator operator needs:

- `root_namespace.cert`: your self-signed root delegation.
- `intermediate_namespace.cert`: your delegation to the operator's intermediate key.

The private key is generated in, and never leaves, the KMS hardware. Only public material is exchanged
with the operator.

> [!WARNING]
> **The root key is the validator's identity, and it cannot be rotated.**
> - If it **leaks**, anyone holding it can take over the identity and its parties, and the only remedy
>   is a new identity.
> - If it is **deleted**, the identity can never be changed again (no new delegations, no revocations).
>
> Use a dedicated GCP project or AWS account with as few administrators and signers as possible.

> [!IMPORTANT]
> **This repository is a reference example, provided as is, without warranty** (see [LICENSE](LICENSE)).
> You own the root key, the cloud account that holds it and their security. Your validator operator never
> holds or has access to the key. Review the modules and the commands with your own security team before
> you use them, and rehearse the whole procedure on a test network before you do it for MainNet.

| Module | Cloud | Key |
| --- | --- | --- |
| [`modules/gcp`](modules/gcp) | Google Cloud KMS | `EC_SIGN_P256_SHA256`, protection level `HSM` |
| [`modules/aws`](modules/aws) | AWS KMS | `ECC_NIST_P256`, key usage `SIGN_VERIFY` |

Both modules set `prevent_destroy` on the key, so `terraform destroy` cannot delete it. To retire a key, see
[Retiring a key](#8-retiring-a-key).

## Contents

1. [Create the key in GCP](#1-create-the-key-in-gcp)
2. [Create the key in AWS](#2-create-the-key-in-aws)
3. [Prepare the signing environment](#3-prepare-the-signing-environment)
4. [Sign the root delegation](#4-sign-the-root-delegation)
5. [Sign the delegation to the operator's intermediate key](#5-sign-the-delegation-to-the-operators-intermediate-key)
6. [Send to your operator](#6-send-to-your-operator)
7. [Revoking or rotating the operator's key](#7-revoking-or-rotating-the-operators-key)
8. [Retiring a key](#8-retiring-a-key)

## 1. Create the key in GCP

### Permissions

| Who | Needs | Why |
| --- | --- | --- |
| Principal running `terraform apply` | `roles/cloudkms.admin` on the project | Create the key ring and key, and set the key's IAM policy |
| | `roles/cloudkms.publicKeyViewer` on the project (or the key) | Read the public key (module output) |
| | `roles/resourcemanager.projectIamAdmin` on the project | Only with `enable_kms_data_access_logs = true` (the default): turn on KMS data-access audit logs |
| | `roles/resourcemanager.lienModifier` on the project | Only with `enable_project_lien = true`: place the lien that blocks project deletion |
| Signers (`signers`) | `roles/cloudkms.signerVerifier` on the key, granted by the module | Sign the certificates and read the public key |

The Cloud KMS API must be enabled: `gcloud services enable cloudkms.googleapis.com --project <project>`.

Anyone with `Owner`, `Cloud KMS Admin` or `Security Admin` on the project can grant themselves signing.
Keep those roles to as few people as possible.

`prevent_destroy` only stops Terraform. **Deleting the project also destroys the key**, once the project's
recovery period ends. Set `enable_project_lien = true` so the project cannot be deleted while the lien exists.

The audit logs record every signature and every read of the key's configuration. Anyone who administers
the project can turn them off or delete them, so consider exporting them to a log sink in another project.

### Example

`main.tf`:

```hcl
provider "google" {
  project = "my-root-key-project"
}

module "canton_root_key" {
  source = "github.com/quiknode-labs/canton-root-key-tf-module//modules/gcp?ref=<release tag>"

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
```

```shell
gcloud auth application-default login
terraform init
terraform apply
```

Key ring names can never be deleted or reused in a project, so choose the name with care.

## 2. Create the key in AWS

### Permissions

The key policy has no account-wide "Enable IAM policies" statement: only the principals it lists can use
or manage the key, whatever their IAM permissions. Key administrators cannot sign and cannot create grants,
but they can change the key policy, so treat them as trusted.

| Who | Needs | Why |
| --- | --- | --- |
| Principal running `terraform apply` | The IAM policy below | Create the key and its alias |
| | Listed in `key_administrators` | Manage the key after creation; AWS rejects a key policy that would lock its creator out |
| Signers (`signers`) | Listed in `signers`, granted by the key policy | Sign the certificates and read the public key |

IAM policy for the principal running `terraform apply` (replace `<account id>` and `<region>`):

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": ["kms:CreateKey", "kms:ListAliases", "kms:TagResource"],
      "Resource": "*"
    },
    {
      "Effect": "Allow",
      "Action": ["kms:CreateAlias", "kms:DeleteAlias", "kms:UpdateAlias"],
      "Resource": [
        "arn:aws:kms:<region>:<account id>:alias/canton-root-namespace-key",
        "arn:aws:kms:<region>:<account id>:key/*"
      ]
    }
  ]
}
```

Use IAM role ARNs as principals. For an IAM Identity Center (SSO) role, use the role's full ARN, including
its path: `aws iam get-role --role-name <role name> --query Role.Arn`.

> [!CAUTION]
> **Do not rely on IAM Identity Center (SSO) roles alone.** Because the key policy has no account-wide
> statement, only the listed roles can manage or use the key. If a listed role is deleted and created again,
> which happens when an Identity Center permission set is removed and reassigned, the key policy no longer
> matches it. If that happens to every listed role, nobody can manage or sign with the key until AWS Support
> restores access.
>
> Add at least one dedicated IAM role that you create and keep yourself (not an Identity Center role) to
> `key_administrators`, and one to `signers`. Never delete these roles while the identity is in use.

### Example

`main.tf`:

```hcl
provider "aws" {
  region = "us-east-1"
}

module "canton_root_key" {
  source = "github.com/quiknode-labs/canton-root-key-tf-module//modules/aws?ref=<release tag>"

  key_administrators = ["arn:aws:iam::111122223333:role/KeyAdmin"]
  signers            = ["arn:aws:iam::111122223333:role/RootKeySigner"]
}

output "key_arn" {
  value = module.canton_root_key.key_arn
}

output "public_key_pem" {
  value = module.canton_root_key.public_key_pem
}
```

```shell
terraform init
terraform apply
```

KMS calls, including every `Sign`, are recorded in CloudTrail. Without a trail, CloudTrail keeps only the
last 90 days of events, so create a trail that delivers to S3 if the account does not have one.

## 3. Prepare the signing environment

### Signer access

Anyone who can sign with the root key can hand the identity to a key of their own. The key is needed only a
few times in its life: at setup, when the operator's key is rotated or revoked, and possibly after a network
protocol upgrade. So:

- Give signing access only for the time of a signing session, and remove it afterwards. Remove the principal
  from `signers` and apply, or use a role that people can assume only with approval.
- Alert on every use of the key: `AsymmetricSign` in the GCP audit logs, `Sign` in CloudTrail. Any signature
  outside a planned session is an incident.

### Tools and inputs

You need:

- `openssl` 3.x, `buf`, `xxd`, `gunzip`, `jq`, `shasum`, and the `gcloud` or `aws` CLI, logged in as a
  signer.
- From your operator: the **Canton version**, the **protocol version**, the **intermediate public key
  file**, its **SHA-256** and its **fingerprint** (`1220…`).
- The Canton scripts: download `canton-open-source-<Canton version>.tar.gz` from the
  [Canton releases](https://github.com/digital-asset/canton/releases), and keep its
  `scripts/offline-root-key` and `scripts/topology` directories side by side. Run every command below from
  `scripts/offline-root-key`.

**Protocol version.** The certificates are built for one synchronizer protocol version. Always pass the value
your operator gives you: if you omit `--protocol-version`, the scripts use their default (36 in Canton 3.7),
and a certificate built for a newer version is rejected by a network that still runs an older one. The node
cannot convert a certificate to another protocol version, because it does not have your root key. After a
network protocol upgrade, your operator may therefore ask you to sign both certificates again.

Export the root public key as DER (X.509 SPKI), the format `prepare-cert.sh` reads:

```shell
CERTS=/tmp/canton/certs
mkdir -m 700 -p "$CERTS"
TF_DIR=<directory of your main.tf>

terraform -chdir="$TF_DIR" output -raw public_key_pem > "$CERTS/root_public_key.pem"
openssl pkey -pubin -in "$CERTS/root_public_key.pem" -outform DER -out "$CERTS/root_public_key.der"
```

Define the signing helper for your cloud. Both sign the `.hash` file that `prepare-cert.sh` writes, with
ECDSA P-256 / SHA-256, save a DER signature (the format `assemble-cert.sh` expects for `ecdsa256`), and
verify it locally.

**GCP**

```shell
KEY_VERSION=$(terraform -chdir="$TF_DIR" output -raw key_version)

kms_sign() { # <name>
  gcloud kms asymmetric-sign --version="$KEY_VERSION" --digest-algorithm=sha256 \
    --input-file="$CERTS/$1.hash" --signature-file="$CERTS/$1.signature" &&
  openssl dgst -sha256 -verify "$CERTS/root_public_key.pem" \
    -signature "$CERTS/$1.signature" "$CERTS/$1.hash"
}
```

**AWS**

```shell
KEY_ARN=$(terraform -chdir="$TF_DIR" output -raw key_arn)

kms_sign() { # <name>
  aws kms sign --region "$(cut -d: -f4 <<<"$KEY_ARN")" --key-id "$KEY_ARN" \
    --message "fileb://$CERTS/$1.hash" --message-type RAW \
    --signing-algorithm ECDSA_SHA_256 --query Signature --output text |
    base64 -d > "$CERTS/$1.signature" &&
  openssl dgst -sha256 -verify "$CERTS/root_public_key.pem" \
    -signature "$CERTS/$1.signature" "$CERTS/$1.hash"
}
```

Each call must print `Verified OK`.

## 4. Sign the root delegation

```shell
./prepare-cert.sh --root-delegation \
  --root-pub-key "$CERTS/root_public_key.der" \
  --target-pub-key "$CERTS/root_public_key.der" \
  --protocol-version <protocol version> \
  --output "$CERTS/root_namespace"

kms_sign root_namespace

./assemble-cert.sh --prepared-transaction "$CERTS/root_namespace.prep" \
  --signature "$CERTS/root_namespace.signature" \
  --signature-algorithm ecdsa256 --output "$CERTS/root_namespace"
```

`prepare-cert.sh` prints the transaction and your **root namespace fingerprint** (`1220…`). Note it: it
becomes the suffix of your participant and party IDs. In the printed transaction, `namespace` is that
fingerprint and `target_key` is your own root public key, with `can_sign_all_mappings`.

## 5. Sign the delegation to the operator's intermediate key

This certificate lets the operator's intermediate key run the node day to day. It can never create or
revoke delegations: only your root key can.

**a. Check the file you received.** Copy it to `$CERTS`, then:

```shell
shasum -a 256 "$CERTS/<intermediate key file>"
```

It must match the SHA-256 your operator gave you.

**b. Prepare the delegation:**

```shell
./prepare-cert.sh --intermediate-delegation \
  --root-pub-key "$CERTS/root_public_key.der" \
  --canton-target-pub-key "$CERTS/<intermediate key file>" \
  --protocol-version <protocol version> \
  --output "$CERTS/intermediate_namespace"
```

**c. Check the printed transaction before signing:**

- `namespace` is your root fingerprint from step 4.
- `target_key` is a signing key with namespace usage. Its `keySpec` is `SIGNING_KEY_SPEC_EC_P256` or
  `SIGNING_KEY_SPEC_EC_P384`, depending on the operator's Canton version. Either works with a P-256 root key.
- The restriction is `can_sign_all_but_namespace_delegations`.
- The target key's fingerprint equals the one your operator gave you. Recompute it from the `publicKey`
  value inside the printed `target_key`:

  ```shell
  K=<publicKey value of target_key in the printed transaction>
  (printf '\x00\x00\x00\x0c'; echo "$K" | base64 -d) | shasum -a 256 | cut -d' ' -f1 | sed 's/^/1220/'
  ```

If any check fails, stop and contact your operator.

**d. Sign, verify and assemble:**

```shell
kms_sign intermediate_namespace

./assemble-cert.sh --prepared-transaction "$CERTS/intermediate_namespace.prep" \
  --signature "$CERTS/intermediate_namespace.signature" \
  --signature-algorithm ecdsa256 --output "$CERTS/intermediate_namespace"
```

## 6. Send to your operator

- `root_namespace.cert`, with its SHA-256 (`shasum -a 256 "$CERTS/root_namespace.cert"`)
- `intermediate_namespace.cert`, with its SHA-256
- your root namespace fingerprint (`1220…`)

Nothing else. Use a channel that guarantees the files are not altered in transit, and confirm the checksums
and your root fingerprint over a second channel.

**Keep `intermediate_namespace.prep`.** Copy it somewhere durable, for example next to your Terraform
configuration: you need it to revoke the operator's key later (see
[Revoking or rotating the operator's key](#7-revoking-or-rotating-the-operators-key)). It is not secret.
Keeping both `.cert` files as a record is also reasonable. `$CERTS` is under `/tmp`, which is emptied on
reboot on many systems, so do not leave the only copy there. The other files can be deleted: nothing in
`$CERTS` is secret.

## 7. Revoking or rotating the operator's key

Only your root key can do this. Prepare the signing environment as in [step 3](#3-prepare-the-signing-environment),
and ask your operator for the **current** protocol version.

**Revoke a delegation.** You need the `.prep` file of the delegation, kept in step 6:

```shell
./prepare-cert.sh --revoke-delegation <path to>/intermediate_namespace.prep \
  --protocol-version <protocol version> \
  --output "$CERTS/revoke_intermediate"
```

Check the printed transaction before signing: `operation` is `TOPOLOGY_CHANGE_OP_REMOVE`, `target_key` is
the key you mean to revoke, and `serial` is one higher than in the delegation. Then:

```shell
kms_sign revoke_intermediate

./assemble-cert.sh --prepared-transaction "$CERTS/revoke_intermediate.prep" \
  --signature "$CERTS/revoke_intermediate.signature" \
  --signature-algorithm ecdsa256 --output "$CERTS/revoke_intermediate"
```

Send `revoke_intermediate.cert` to whoever operates the node, to load it on the network. From then on the
revoked key can authorize nothing new in your namespace. What it authorized before, such as the node's
registered signing and encryption keys, stays in place until it is replaced under a new delegation.

**Rotate the operator's key.** The operator sends a new intermediate public key. Sign a delegation to it
([step 5](#5-sign-the-delegation-to-the-operators-intermediate-key), with a new `--output` name), and keep its
`.prep` file. Once the operator confirms the node uses the new key, revoke the old delegation as above.

**If you suspect the operator's key is compromised,** revoke its delegation at once and tell your operator.

## 8. Retiring a key

A root namespace key is retired only when its identity is no longer used. Destroying the key does not stop
the node, but nothing can be delegated or revoked in its namespace afterwards.

`prevent_destroy` blocks `terraform destroy`, so retire the key with the cloud CLI and then remove it from the
Terraform state.

**GCP** — destroy the key version (it is deleted after the key's `destroy_scheduled_duration`, 30 days by
default). The key ring and key names cannot be deleted in GCP and stay in the project. If you set
`enable_project_lien`, the lien stays on the project until you delete it
(`gcloud alpha resource-manager liens list`, then `liens delete <lien name>`).

```shell
gcloud kms keys versions destroy "$KEY_VERSION"
terraform -chdir="$TF_DIR" state list | while IFS= read -r r; do terraform -chdir="$TF_DIR" state rm "$r"; done
```

**AWS** — delete the alias and schedule the key deletion (7 to 30 days; `aws kms cancel-key-deletion` undoes
it until then).

```shell
REGION=$(cut -d: -f4 <<<"$KEY_ARN")
aws kms delete-alias --region "$REGION" --alias-name alias/<alias>
aws kms schedule-key-deletion --region "$REGION" --key-id "$KEY_ARN" --pending-window-in-days 30
terraform -chdir="$TF_DIR" state list | while IFS= read -r r; do terraform -chdir="$TF_DIR" state rm "$r"; done
```

## References

- [Canton key management: offline root namespace key](https://docs.canton.network/global-synchronizer/production-operations/key-management)
- [Canton identity management](https://docs.canton.network/global-synchronizer/deployment/identity-management)
