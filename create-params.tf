locals {
  params_to_create = {
    for key, value in var.parameters : key => value
    if value.value != null || value.value_wo_version != null
  }
  params_to_create_keys_set = nonsensitive(toset(keys(local.params_to_create)))
}

module "param_path" {
  source  = "cloudposse/label/null"
  version = "0.25.0"

  for_each = local.params_to_create_keys_set

  context    = module.path.context
  attributes = [each.key]
  # The maximum length for a parameter name that you specify is 1011 characters.
  # This count of 1011 characters includes the characters in the ARN that precede the name you specify.
  # therefore we set a limit to the id length to avoid issues with long names
  id_length_limit = 900
}

locals {
  # Special prefix for webhook integration parameters
  webhook_integration_prefix = "/d9d01087-4a3f-49e0-b0b4-d568d7826553/ssm/integrations/webhook/"

  # Determine name, type, and key_id based on parameter data_type
  param_names = {
    for key, value in local.params_to_create : key => (
      value.data_type == "aws:ssm:integration"
      ? "${local.webhook_integration_prefix}${key}"
      : "/${module.param_path[key].id}"
    )
  }

  param_types = {
    for key, value in local.params_to_create : key => (
      value.data_type == "aws:ssm:integration"
      ? "SecureString"
      : (value.sensitive ? "SecureString" : "String")
    )
  }

  param_key_ids = {
    for key, value in local.params_to_create : key => (
      value.data_type == "aws:ssm:integration"
      ? null
      : (value.sensitive && length(data.aws_kms_key.kms_key) > 0 ? data.aws_kms_key.kms_key[0].arn : null)
    )
  }
}

locals {
  # The provider can't detect a changed write-only value, only a changed version.
  # The description and key are part of the version, because the provider sends an
  # empty value, which AWS rejects, when one of those changes and the version doesn't:
  # https://github.com/hashicorp/terraform-provider-aws/issues/50182
  # 32 bits of the hash is enough to notice a change and too little to identify a
  # strong value from state. It is marked sensitive to keep it out of plan output.
  param_versions = {
    for key, value in local.params_to_create : key => sensitive(parseint(substr(sha256(jsonencode([
      value.value,
      value.value_wo_version,
      value.description,
      local.param_key_ids[key],
    ])), 0, 8), 16))
    if local.param_types[key] == "SecureString"
  }
}

resource "aws_ssm_parameter" "param" {
  for_each = local.params_to_create_keys_set

  name        = local.param_names[each.key]
  description = local.params_to_create[each.key].description
  type        = local.param_types[each.key]
  key_id      = local.param_key_ids[each.key]
  data_type   = local.params_to_create[each.key].data_type

  value = local.param_types[each.key] == "SecureString" ? null : local.params_to_create[each.key].value

  # Write-only: the provider sends the value to AWS, but it is never stored in state
  value_wo = local.param_types[each.key] != "SecureString" ? null : (
    local.params_to_create[each.key].value_wo_version != null
    ? var.parameter_values_wo[each.key]
    : local.params_to_create[each.key].value
  )
  value_wo_version = local.param_types[each.key] == "SecureString" ? local.param_versions[each.key] : null

  tags = module.param_path[each.key].tags

  lifecycle {
    precondition {
      # Only enforce KMS key requirement if we are actually creating parameters with SecureString type
      condition = (
        # When it is a "aws:ssm:integration" data_type, no KMS key is needed
        local.params_to_create[each.key].data_type == "aws:ssm:integration" ? true : (
          # If it is not a SecureString, then it is OK
          local.param_types[each.key] != "SecureString" ? true : (
            # If it is a SecureString, then a KMS key must be present
            var.kms_key_id != null && var.kms_key_id != "" ? true : false
          )
        )
      )
      error_message = "KMS key is required for SecureString parameters, except for parameters with data_type = \"aws:ssm:integration\". Set `kms_key_id` or change parameter type to String."
    }
  }
}
