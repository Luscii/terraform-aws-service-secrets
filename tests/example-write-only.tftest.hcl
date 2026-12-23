# Plans the example, because `terraform validate` runs no validations or preconditions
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

run "example_applies" {
  module {
    source = "./examples/write-only"
  }

  variables {
    kms_key_id     = "alias/test"
    attio_api_key  = "attio"
    session_secret = "session"
    smtp_url       = "smtp"
  }

  assert {
    condition     = length(output.container_definition) == 3
    error_message = "The example must create both secrets and the parameter"
  }
}
