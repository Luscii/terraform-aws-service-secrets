mock_provider "aws" {
  mock_data "aws_kms_key" {
    defaults = {
      arn = "arn:aws:kms:eu-central-1:123456789012:key/11111111-2222-3333-4444-555555555555"
    }
  }

  # The mock would return random text, which is not a valid policy to merge
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
}

variables {
  kms_key_id = "alias/test"
  # `terraform test` can't apply when an ephemeral root variable is left unset
  secret_values_wo    = {}
  parameter_values_wo = {}
}

# The mock fills in `value` with random text when it is left unset
run "only_encrypted_values_are_write_only" {
  variables {
    parameters = {
      plain   = { value = "first" }
      dsn     = { value = "first", sensitive = true, description = "Database" }
      webhook = { value = "first", data_type = "aws:ssm:integration" }
    }
  }

  assert {
    condition = (
      aws_ssm_parameter.param["dsn"].type == "SecureString"
      && aws_ssm_parameter.param["webhook"].type == "SecureString"
      && aws_ssm_parameter.param["plain"].type == "String"
    )
    error_message = "Sensitive and webhook parameters must be encrypted, others not"
  }

  assert {
    condition     = nonsensitive(aws_ssm_parameter.param["dsn"].value) != "first"
    error_message = "value must stay unset for a sensitive parameter, it is stored in state"
  }

  assert {
    condition     = nonsensitive(aws_ssm_parameter.param["webhook"].value) != "first"
    error_message = "value must stay unset for a webhook parameter, it is stored in state"
  }

  assert {
    condition     = nonsensitive(aws_ssm_parameter.param["dsn"].value_wo_version) == parseint(substr(sha256(jsonencode(["first", null, "Database", "arn:aws:kms:eu-central-1:123456789012:key/11111111-2222-3333-4444-555555555555"])), 0, 8), 16) && nonsensitive(aws_ssm_parameter.param["webhook"].value_wo_version) != null
    error_message = "An encrypted parameter needs a version that is derived from its value, description and key"
  }

  assert {
    condition     = nonsensitive(aws_ssm_parameter.param["plain"].value) == "first" && aws_ssm_parameter.param["plain"].value_wo_version == null
    error_message = "A parameter that isn't encrypted must keep using value"
  }
}

# Terraform only writes the value again when the version changes
run "changed_value_changes_the_version" {
  variables {
    parameters = { dsn = { value = "second", sensitive = true, description = "Database" } }
  }

  assert {
    condition     = nonsensitive(aws_ssm_parameter.param["dsn"].value_wo_version) == parseint(substr(sha256(jsonencode(["second", null, "Database", "arn:aws:kms:eu-central-1:123456789012:key/11111111-2222-3333-4444-555555555555"])), 0, 8), 16)
    error_message = "A changed value must change the version, otherwise it is never written"
  }

  assert {
    condition     = output.parameters["dsn"].arn == run.only_encrypted_values_are_write_only.parameters["dsn"].arn
    error_message = "A changed value must keep the parameter and its ARN"
  }
}

# Without a new version the provider sends an empty value, and AWS rejects it
run "changed_description_changes_the_version" {
  variables {
    parameters = { dsn = { value = "second", sensitive = true, description = "Changed" } }
  }

  assert {
    condition     = nonsensitive(aws_ssm_parameter.param["dsn"].value_wo_version) == parseint(substr(sha256(jsonencode(["second", null, "Changed", "arn:aws:kms:eu-central-1:123456789012:key/11111111-2222-3333-4444-555555555555"])), 0, 8), 16)
    error_message = "A changed description must change the version, otherwise the apply fails"
  }
}

run "ephemeral_value_uses_the_given_version" {
  variables {
    parameters          = { dsn = { value_wo_version = 3, sensitive = true, description = "Changed" } }
    parameter_values_wo = { dsn = "second" }
  }

  assert {
    condition     = nonsensitive(aws_ssm_parameter.param["dsn"].value_wo_version) == parseint(substr(sha256(jsonencode([null, 3, "Changed", "arn:aws:kms:eu-central-1:123456789012:key/11111111-2222-3333-4444-555555555555"])), 0, 8), 16)
    error_message = "The version must follow the given value_wo_version"
  }

  assert {
    condition     = nonsensitive(aws_ssm_parameter.param["dsn"].value) != "second"
    error_message = "value must stay unset, it is stored in state"
  }

  assert {
    condition     = output.parameters["dsn"].arn == run.only_encrypted_values_are_write_only.parameters["dsn"].arn
    error_message = "Moving a parameter to value_wo_version must keep the parameter and its ARN"
  }
}

run "webhook_accepts_an_ephemeral_value_without_a_kms_key" {
  command = plan

  variables {
    kms_key_id          = null
    parameters          = { hook = { value_wo_version = 1, data_type = "aws:ssm:integration" } }
    parameter_values_wo = { hook = "token" }
  }

  assert {
    condition     = length(output.container_definition) == 1
    error_message = "The webhook parameter must be created"
  }
}

# The data source has no description or data_type, which used to fail the plan
run "existing_parameter_is_not_decrypted" {
  variables {
    parameters = {
      shared = { value_from_arn = "arn:aws:ssm:eu-central-1:123456789012:parameter/shared/config" }
      made   = { value = "x" }
    }
  }

  assert {
    condition     = data.aws_ssm_parameter.existing["shared"].with_decryption == false
    error_message = "An existing parameter must not be decrypted, its value is stored in state"
  }

  assert {
    condition     = output.parameters["shared"].description == null && output.parameters["shared"].data_type == null
    error_message = "The outputs must work without the attributes the data source lacks"
  }

  assert {
    condition     = length(output.container_definition) == 2
    error_message = "Both parameters must be in the container definition"
  }
}

run "missing_ephemeral_value_fails" {
  command = plan

  variables {
    parameters = { dsn = { value_wo_version = 1, sensitive = true } }
  }

  expect_failures = [var.parameter_values_wo]
}

run "null_ephemeral_value_fails" {
  command = plan

  variables {
    parameters          = { dsn = { value_wo_version = 1, sensitive = true } }
    parameter_values_wo = { dsn = null }
  }

  expect_failures = [var.parameter_values_wo]
}

# The provider would put the real value in state on the next read
run "empty_ephemeral_value_fails" {
  command = plan

  variables {
    parameters          = { dsn = { value_wo_version = 1, sensitive = true } }
    parameter_values_wo = { dsn = "" }
  }

  expect_failures = [var.parameter_values_wo]
}

run "empty_sensitive_value_fails" {
  command = plan

  variables {
    parameters = { dsn = { value = "", sensitive = true } }
  }

  expect_failures = [var.parameters]
}

run "empty_webhook_value_fails" {
  command = plan

  variables {
    parameters = { hook = { value = "", data_type = "aws:ssm:integration" } }
  }

  expect_failures = [var.parameters]
}

run "ephemeral_value_without_a_parameter_fails" {
  command = plan

  variables {
    parameters          = { dsn = { value = "x", sensitive = true } }
    parameter_values_wo = { dsn = "y" }
  }

  expect_failures = [var.parameter_values_wo]
}

run "version_together_with_value_fails" {
  command = plan

  variables {
    parameters          = { dsn = { value = "x", value_wo_version = 1, sensitive = true } }
    parameter_values_wo = { dsn = "y" }
  }

  expect_failures = [var.parameters]
}

run "version_without_encryption_fails" {
  command = plan

  variables {
    parameters          = { dsn = { value_wo_version = 1 } }
    parameter_values_wo = { dsn = "y" }
  }

  expect_failures = [var.parameters]
}

run "missing_kms_key_fails" {
  command = plan

  variables {
    kms_key_id = null
    parameters = { dsn = { value = "x", sensitive = true } }
  }

  expect_failures = [aws_ssm_parameter.param]
}
