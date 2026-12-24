terraform {
  required_version = ">= 1.11.4"

  required_providers {
    aws = {
      source = "hashicorp/aws"
    }
  }
}

module "service_secrets" {
  source = "../../"

  secrets = {
    shared = { value_from_arn = "arn:aws:secretsmanager:eu-central-1:123456789012:secret:shared-AbCdEf" }
  }
}

output "container_definition" {
  value     = module.service_secrets.container_definition
  sensitive = true
}
