locals {
  secrets_to_create = {
    for key, value in var.secrets : key => value
    if value.value != null || value.value_wo_version != null
  }
  secrets_to_create_keys_set = nonsensitive(toset(keys(local.secrets_to_create)))
}

module "secret_path" {
  source  = "cloudposse/label/null"
  version = "0.25.0"

  for_each = local.secrets_to_create_keys_set

  context    = module.path.context
  attributes = [each.key]
}

locals {
  # The provider can't detect a changed write-only value, only a changed version.
  # For secrets with a `value` the version is derived from that value, so changing
  # it still updates the secret. 32 bits of the hash is enough to notice a change
  # and too little to identify a strong value from state.
  secret_versions = {
    for key, value in local.secrets_to_create : key => (
      value.value_wo_version != null
      ? value.value_wo_version
      : parseint(substr(sha256(value.value), 0, 8), 16)
    )
  }
}

resource "aws_secretsmanager_secret" "secrets" {
  for_each = local.secrets_to_create_keys_set

  name        = module.secret_path[each.key].id
  description = local.secrets_to_create[each.key].description
  kms_key_id  = data.aws_kms_key.kms_key[0].arn

  tags = module.secret_path[each.key].tags

  lifecycle {
    precondition {
      condition     = var.kms_key_id != null && var.kms_key_id != ""
      error_message = "KMS key is required to create secrets. Set `kms_key_id`, or use `value_from_arn` to reference an existing secret."
    }
  }
}

resource "aws_secretsmanager_secret_version" "secrets" {
  for_each = local.secrets_to_create_keys_set

  secret_id = aws_secretsmanager_secret.secrets[each.key].id

  # Write-only: the provider sends the value to AWS, but it is never stored in state
  secret_string_wo = (
    local.secrets_to_create[each.key].value_wo_version != null
    ? var.secret_values_wo[each.key]
    : local.secrets_to_create[each.key].value
  )
  secret_string_wo_version = local.secret_versions[each.key]
}
