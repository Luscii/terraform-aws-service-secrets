# terraform-aws-service-secrets
Module to handle secrets for AWS (ECS) services

## Usage

From 2.0.0 on, every release is in our private Terraform registry:

```terraform
module "service_secrets" {
  source  = "registry.connectstudios.com/luscii/service-secrets/aws"
  version = "~> 2.0"

  # ...
}
```

`terraform init` then needs a login to the registry:
[on your own machine or in GitHub Actions](https://github.com/OmronHealthCare-OHI/terraform-credentials-registry#readme).
A published version can't be changed or removed, so to correct one, release a new
one.

Without a login, use the module from GitHub:
`git::https://github.com/Luscii/terraform-aws-service-secrets?ref=2.0.0`.

## Example

```terraform
module "service_secrets" {
  source = "./"

  kms_key_id = "<KMS_KEY_ID>"
  secrets = {
    db_pass = {
      value       = "DatabaseP@ssw0rd!"
      description = "Password for the Database"
    }
    use_already_set_secret = {
      value_from_arn = "arn:aws:secretsmanager:<REGION>:<ACCOUNT_ID>:secret:<SECRET_NAME>"
      description    = "Secret that has already been set can also be reused"
    }
  }
  parameters = {
    param = {
      value = "foo"
      description = "System parameter"
    },
    set_param = {
      value_from_arn = "arn:aws:ssm:region:account-id:parameter/parameter-name"
      description = "Parameter that has already been set can also be reused"
    }
  }
}

resource "aws_iam_role_policy" "execution" {
  name = "execution-role"
  role = "{{ExecutionRoleId}}"
  policy = module.service_secrets.iam_policy_document
}

module "container_definition" {
  source  = "cloudposse/ecs-container-definition/aws"
  version = "0.61.1"

  container_name = "service"
  container_image = "docker/service-image"

  environment = [
    {
      name  = "ENVIRONMENT",
      value = "production"
    }
  ]
  secrets     = module.service_secrets.container_definition
}
```

## Secret values and Terraform state

The module creates secrets and encrypted parameters with write-only arguments, so their values are never stored in Terraform state. A parameter is encrypted with `sensitive = true` or `data_type = "aws:ssm:integration"`. The value of any other parameter is stored in state.

There are two ways to pass a value:

| | `value` | `value_wo_version` with `secret_values_wo` or `parameter_values_wo` |
|---|---|---|
| In state | No, only a 32-bit hash that triggers an update | No |
| In a saved plan file | Possible | No |
| To write a changed value | Change the value | Change the value and raise `value_wo_version` |

```terraform
variable "attio_api_key" {
  type      = string
  ephemeral = true
  sensitive = true
}

module "service_secrets" {
  source = "./"

  kms_key_id = "<KMS_KEY_ID>"
  secrets = {
    ATTIO_API_KEY = {
      value_wo_version = 1
      description      = "API key for Attio"
    }
  }
  secret_values_wo = {
    ATTIO_API_KEY = var.attio_api_key
  }

  # The same for a parameter
  parameters = {
    SMTP_URL = {
      value_wo_version = 1
      sensitive        = true
    }
  }
  parameter_values_wo = {
    SMTP_URL = var.smtp_url
  }
}
```

See [examples/write-only](examples/write-only) for a complete configuration. Keep in mind:

- **Changing only the value does nothing** for an entry with `value_wo_version`: Terraform reports no changes. Raise the number as well.
- **The value must be available in every plan, apply and destroy**, also when applying a saved plan. In a pipeline, both the plan job and the apply job need it.
- **Use `value_wo_version` for weak values**, such as a short password. The hash of a `value` in state lets someone who can read the state check guesses.
- **The module controls only its own state entries.** A value that comes from another resource, such as `random_password`, is still in state through that resource.
- **Referenced values stay out of state too.** For an encrypted parameter with `value_from_arn`, state holds only the encrypted text.

Encrypted parameters differ from secrets in three ways:

- **Changing the description or KMS key writes the value again**, as a new version of the parameter. Terraform's value then replaces one that was changed outside Terraform.
- **Don't change the description or KMS key outside Terraform.** The next apply then fails with `Value '' at 'value' failed to satisfy constraint`, because of [a bug in the AWS provider](https://github.com/hashicorp/terraform-provider-aws/issues/50182). To recover, undo the change, or change the value, the description or `value_wo_version` in Terraform.
- **The `version` in the `parameters` output can be one behind** after an apply that changed only the value. The next apply corrects it.

## Upgrading from 1.x to 2.0

Existing calls keep working without changes to the inputs. Before you upgrade:

1. Use Terraform 1.11.4 or later and version 6.50 or later of the AWS provider.
2. Allow `secretsmanager:ListSecretVersionIds` for the roles that plan and apply, next to the permissions they already have. The provider uses it to read a write-only secret.
3. Set `kms_key_id` if you create secrets. Version 1.x created nothing without it and gave no error; 2.0 fails the plan.

The first plan updates each `aws_secretsmanager_secret_version` in place. That removes the value from state and writes nothing to Secrets Manager: the secret, its ARN and its current value stay the same, even if the value was changed outside Terraform.

Each encrypted `aws_ssm_parameter` is also updated in place and keeps its ARN, but **the upgrade writes its value again**. If the value was changed outside Terraform, put the new value in your configuration first. After the upgrade, Terraform no longer notices or reverts such a change.

Older versions of the state file still contain the old values if the state bucket keeps versions. **Rotate each secret and encrypted parameter after upgrading** if others could read that state.

To move a secret from `value` to `value_wo_version`, change its entry and pass the value through `secret_values_wo`. The secret and its ARN stay the same, and the value is written as a new version. For a parameter, use `parameter_values_wo`.

## Configuration
<!-- BEGIN_TF_DOCS -->
### Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.11.4 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.50 |

### Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | 6.75.0 |

### Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_base_id"></a> [base\_id](#module\_base\_id) | cloudposse/label/null | 0.25.0 |
| <a name="module_param_path"></a> [param\_path](#module\_param\_path) | cloudposse/label/null | 0.25.0 |
| <a name="module_path"></a> [path](#module\_path) | cloudposse/label/null | 0.25.0 |
| <a name="module_secret_path"></a> [secret\_path](#module\_secret\_path) | cloudposse/label/null | 0.25.0 |

### Resources

| Name | Type |
| ---- | ---- |
| [aws_secretsmanager_secret.secrets](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/secretsmanager_secret) | resource |
| [aws_secretsmanager_secret_version.secrets](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/secretsmanager_secret_version) | resource |
| [aws_ssm_parameter.param](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssm_parameter) | resource |
| [aws_iam_policy_document.access](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.params_access](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.secrets_access](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_kms_key.kms_key](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/kms_key) | data source |
| [aws_kms_key.secrets](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/kms_key) | data source |
| [aws_secretsmanager_secret.existing](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/secretsmanager_secret) | data source |
| [aws_ssm_parameter.existing](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/ssm_parameter) | data source |

### Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_context"></a> [context](#input\_context) | Single object for setting entire context at once.<br/>See description of individual variables for details.<br/>Leave string and numeric variables as `null` to use default value.<br/>Individual variable settings (non-null) override settings in context object,<br/>except for attributes, tags, and additional\_tag\_map, which are merged. | `any` | <pre>{<br/>  "additional_tag_map": {},<br/>  "attributes": [],<br/>  "delimiter": null,<br/>  "descriptor_formats": {},<br/>  "enabled": true,<br/>  "environment": null,<br/>  "id_length_limit": null,<br/>  "label_key_case": null,<br/>  "label_order": [],<br/>  "label_value_case": null,<br/>  "labels_as_tags": [<br/>    "unset"<br/>  ],<br/>  "name": null,<br/>  "namespace": null,<br/>  "regex_replace_chars": null,<br/>  "stage": null,<br/>  "tags": {},<br/>  "tenant": null<br/>}</pre> | no |
| <a name="input_kms_key_id"></a> [kms\_key\_id](#input\_kms\_key\_id) | KMS Key identifier to be used to encrypt the secret values in the versions stored in this secret. Can be in any of the formats: Key ID, Key ARN, Alias Name, Alias ARN | `string` | `null` | no |
| <a name="input_parameter_values_wo"></a> [parameter\_values\_wo](#input\_parameter\_values\_wo) | Values for the parameters that set `value_wo_version`, by the same key. Ephemeral: never stored in state or plan files, so the value must be available in every plan and apply, including the apply of a saved plan. | `map(string)` | `{}` | no |
| <a name="input_parameters"></a> [parameters](#input\_parameters) | Map of parameters, each key will be the name. Set one of these per parameter:<br/>- `value`: creates a parameter with this value. For an encrypted parameter (`sensitive = true`, or data\_type `aws:ssm:integration`) the value is not stored in state, only a short hash that triggers an update when the value changes. It can appear in a saved plan file.<br/>- `value_wo_version`: creates an encrypted parameter with the value from `parameter_values_wo` under the same key, which is stored in neither state nor plan files. Raise the number to write a changed value.<br/>- `value_from_arn`: adds the arn of an existing parameter to the outputs.<br/>A parameter with `sensitive = true` requires `kms_key_id`. | <pre>map(<br/>    object({<br/>      data_type        = optional(string, "text")<br/>      description      = optional(string)<br/>      sensitive        = optional(bool, false)<br/>      tier             = optional(string, "Advanced")<br/>      value            = optional(string)<br/>      value_wo_version = optional(number)<br/>      value_from_arn   = optional(string)<br/>    })<br/>  )</pre> | `{}` | no |
| <a name="input_path_delimiter"></a> [path\_delimiter](#input\_path\_delimiter) | Delimiter to use in the path creation | `string` | `"/"` | no |
| <a name="input_path_tags"></a> [path\_tags](#input\_path\_tags) | Additional tags for appending to the context and label tags for the path | `map(string)` | `{}` | no |
| <a name="input_secret_values_wo"></a> [secret\_values\_wo](#input\_secret\_values\_wo) | Values for the secrets that set `value_wo_version`, by the same key. Ephemeral: never stored in state or plan files, so the value must be available in every plan and apply, including the apply of a saved plan. | `map(string)` | `{}` | no |
| <a name="input_secrets"></a> [secrets](#input\_secrets) | Map of secrets, each key will be the name. Set one of these per secret:<br/>- `value`: creates a secret with this value. The value is not stored in state, only a short hash of it that triggers an update when the value changes. It can appear in a saved plan file.<br/>- `value_wo_version`: creates a secret with the value from `secret_values_wo` under the same key, which is stored in neither state nor plan files. Raise the number to write a changed value.<br/>- `value_from_arn`: adds the arn of an existing secret to the outputs.<br/>Creating a secret requires `kms_key_id`. | <pre>map(object({<br/>    value            = optional(string)<br/>    value_wo_version = optional(number)<br/>    description      = optional(string)<br/>    value_from_arn   = optional(string)<br/>  }))</pre> | `{}` | no |

### Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_arns"></a> [arns](#output\_arns) | List of ARNs of the secrets and SSM Params |
| <a name="output_container_definition"></a> [container\_definition](#output\_container\_definition) | List of secrets and SSM Parameter maps in the format: { name = <name>, valueFrom = <arn> } - to use in container definitions |
| <a name="output_iam_policy_document"></a> [iam\_policy\_document](#output\_iam\_policy\_document) | IAM policy document containing permissions for accessing the defined secrets and SSM parameters - to use in the Task Execution role |
| <a name="output_kms_key_arn"></a> [kms\_key\_arn](#output\_kms\_key\_arn) | ARN of the KMS key used to encrypt the secret values, if provided |
| <a name="output_kms_key_id"></a> [kms\_key\_id](#output\_kms\_key\_id) | ID of the KMS key used to encrypt the secret values, if provided |
| <a name="output_parameters"></a> [parameters](#output\_parameters) | Map of SSM parameters, each key is the name, the value is the parameter resource metadata (excluding parameter values). The description and data\_type are null for existing parameters. |
| <a name="output_parameters_arns"></a> [parameters\_arns](#output\_parameters\_arns) | List of ARNs of the SSM parameters - to use in IAM policies |
| <a name="output_parameters_iam_policy_document"></a> [parameters\_iam\_policy\_document](#output\_parameters\_iam\_policy\_document) | IAM policy document containing permissions for accessing the defined SSM parameters - to use in the Task Execution role |
| <a name="output_params_container_definition"></a> [params\_container\_definition](#output\_params\_container\_definition) | List of SSM Parameter maps in the format: { name = <name>, valueFrom = <arn> } - to use in container definitions |
| <a name="output_secret_arns"></a> [secret\_arns](#output\_secret\_arns) | List of ARNs of the secrets - to use in IAM policies |
| <a name="output_secret_version_ids"></a> [secret\_version\_ids](#output\_secret\_version\_ids) | Map of secret version IDs, each key is the name, the value is the secret version ID |
| <a name="output_secrets"></a> [secrets](#output\_secrets) | Map of secrets, each key is the name, the value is the secret resource metadata (excluding secret values) |
| <a name="output_secrets_container_definition"></a> [secrets\_container\_definition](#output\_secrets\_container\_definition) | List of secrets maps in the format: { name = <name>, valueFrom = <arn> } - to use in container definitions |
| <a name="output_secrets_iam_policy_document"></a> [secrets\_iam\_policy\_document](#output\_secrets\_iam\_policy\_document) | IAM policy document containing permissions for accessing the defined secrets - to use in the Task Execution role |
<!-- END_TF_DOCS -->
