module "label" {
  source  = "cloudposse/label/null"
  version = "0.25.0"

  namespace = "luscii"
  stage     = "tst"
  name      = "website"
}

module "service_secrets" {
  # checkov:skip=CKV2_AWS_34: False positive, the parameter is a SecureString. Checkov can't resolve the type inside the module.
  source = "../../"

  context    = module.label.context
  kms_key_id = var.kms_key_id

  secrets = {
    # Never stored in state or plan files. Raise the version to write a changed value.
    ATTIO_API_KEY = {
      value_wo_version = 1
      description      = "API key for Attio"
    }
    # Not stored in state either, and updated when the value changes, but it can
    # appear in a saved plan file.
    SESSION_SECRET = {
      value       = var.session_secret
      description = "Signs the session cookies"
    }
  }

  secret_values_wo = {
    ATTIO_API_KEY = var.attio_api_key
  }

  # Sensitive parameters work the same way
  parameters = {
    SMTP_URL = {
      value_wo_version = 1
      sensitive        = true
      description      = "Mail server with credentials"
    }
  }

  parameter_values_wo = {
    SMTP_URL = var.smtp_url
  }
}
