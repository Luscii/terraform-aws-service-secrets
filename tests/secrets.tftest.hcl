mock_provider "aws" {
  mock_data "aws_kms_key" {
    defaults = {
      arn = "arn:aws:kms:eu-central-1:123456789012:key/11111111-2222-3333-4444-555555555555"
    }
  }

  mock_data "aws_secretsmanager_secret" {
    defaults = {
      kms_key_id = "alias/shared"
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

# A `value` goes through the write-only argument, so it isn't in state
run "value_is_not_stored" {
  variables {
    secrets = {
      db_pass = { value = "first", description = "Database password" }
    }
  }

  assert {
    condition     = aws_secretsmanager_secret_version.secrets["db_pass"].secret_string == null
    error_message = "secret_string must stay unset, it is stored in state"
  }

  assert {
    condition     = nonsensitive(aws_secretsmanager_secret_version.secrets["db_pass"].secret_string_wo_version) == parseint(substr(sha256("first"), 0, 8), 16)
    error_message = "The version must be derived from the value"
  }

  assert {
    condition     = contains(keys(output.secrets), "db_pass")
    error_message = "The secret must be in the outputs"
  }
}

run "changed_value_changes_the_version" {
  variables {
    secrets = {
      db_pass = { value = "second", description = "Database password" }
    }
  }

  assert {
    condition     = nonsensitive(aws_secretsmanager_secret_version.secrets["db_pass"].secret_string_wo_version) != parseint(substr(sha256("first"), 0, 8), 16)
    error_message = "A changed value must change the version, otherwise it is never written"
  }

  assert {
    condition     = output.secrets["db_pass"].arn == run.value_is_not_stored.secrets["db_pass"].arn
    error_message = "A changed value must keep the secret and its ARN"
  }
}

run "ephemeral_value_uses_the_given_version" {
  variables {
    secrets = {
      db_pass = { value_wo_version = 3, description = "Database password" }
    }
    secret_values_wo = { db_pass = "second" }
  }

  assert {
    condition     = nonsensitive(aws_secretsmanager_secret_version.secrets["db_pass"].secret_string_wo_version) == 3
    error_message = "The version must be the given value_wo_version"
  }

  assert {
    condition     = aws_secretsmanager_secret_version.secrets["db_pass"].secret_string == null
    error_message = "secret_string must stay unset, it is stored in state"
  }

  assert {
    condition     = output.secrets["db_pass"].arn == run.value_is_not_stored.secrets["db_pass"].arn
    error_message = "Moving a secret to value_wo_version must keep the secret and its ARN"
  }
}

run "both_kinds_together" {
  command = plan

  variables {
    secrets = {
      db_pass = { value = "first" }
      api_key = { value_wo_version = 1 }
    }
    secret_values_wo = { api_key = "key" }
  }

  assert {
    condition     = length(output.container_definition) == 2
    error_message = "Both secrets must be in the container definition"
  }
}

run "missing_ephemeral_value_fails" {
  command = plan

  variables {
    secrets = { api_key = { value_wo_version = 1 } }
  }

  expect_failures = [var.secret_values_wo]
}

run "null_ephemeral_value_fails" {
  command = plan

  variables {
    secrets          = { api_key = { value_wo_version = 1 } }
    secret_values_wo = { api_key = null }
  }

  expect_failures = [var.secret_values_wo]
}

run "ephemeral_value_without_a_secret_fails" {
  command = plan

  variables {
    secrets          = { api_key = { value = "x" } }
    secret_values_wo = { api_key = "key" }
  }

  expect_failures = [var.secret_values_wo]
}

run "version_together_with_value_fails" {
  command = plan

  variables {
    secrets          = { api_key = { value = "x", value_wo_version = 1 } }
    secret_values_wo = { api_key = "key" }
  }

  expect_failures = [var.secrets]
}

run "missing_kms_key_fails" {
  command = plan

  variables {
    kms_key_id = null
    secrets    = { db_pass = { value = "first" } }
  }

  expect_failures = [aws_secretsmanager_secret.secrets]
}

run "empty_kms_key_fails" {
  command = plan

  variables {
    kms_key_id = ""
    secrets    = { db_pass = { value = "first" } }
  }

  expect_failures = [aws_secretsmanager_secret.secrets]
}

# Through a wrapper, because the ARN comes from the sensitive `secrets` input and
# a root module may not output sensitive values
run "existing_secret_needs_no_kms_key" {
  module {
    source = "./tests/existing-secret"
  }

  assert {
    condition     = nonsensitive(output.container_definition[0].valueFrom) == "arn:aws:secretsmanager:eu-central-1:123456789012:secret:shared-AbCdEf"
    error_message = "An existing secret must be in the container definition"
  }
}
