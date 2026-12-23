variable "context" {
  type = any
  default = {
    enabled             = true
    namespace           = null
    tenant              = null
    environment         = null
    stage               = null
    name                = null
    delimiter           = null
    attributes          = []
    tags                = {}
    additional_tag_map  = {}
    regex_replace_chars = null
    label_order         = []
    id_length_limit     = null
    label_key_case      = null
    label_value_case    = null
    descriptor_formats  = {}
    # Note: we have to use [] instead of null for unset lists due to
    # https://github.com/hashicorp/terraform/issues/28137
    # which was not fixed until Terraform 1.0.0,
    # but we want the default to be all the labels in `label_order`
    # and we want users to be able to prevent all tag generation
    # by setting `labels_as_tags` to `[]`, so we need
    # a different sentinel to indicate "default"
    labels_as_tags = ["unset"]
  }
  description = <<-EOT
    Single object for setting entire context at once.
    See description of individual variables for details.
    Leave string and numeric variables as `null` to use default value.
    Individual variable settings (non-null) override settings in context object,
    except for attributes, tags, and additional_tag_map, which are merged.
  EOT

  validation {
    condition     = lookup(var.context, "label_key_case", null) == null ? true : contains(["lower", "title", "upper"], var.context["label_key_case"])
    error_message = "Allowed values: `lower`, `title`, `upper`."
  }

  validation {
    condition     = lookup(var.context, "label_value_case", null) == null ? true : contains(["lower", "title", "upper", "none"], var.context["label_value_case"])
    error_message = "Allowed values: `lower`, `title`, `upper`, `none`."
  }
}

variable "path_delimiter" {
  type        = string
  description = "Delimiter to use in the path creation"
  default     = "/"
}

variable "kms_key_id" {
  type        = string
  description = "KMS Key identifier to be used to encrypt the secret values in the versions stored in this secret. Can be in any of the formats: Key ID, Key ARN, Alias Name, Alias ARN"
  default     = null
}

variable "secrets" {
  type = map(object({
    value            = optional(string)
    value_wo_version = optional(number)
    description      = optional(string)
    value_from_arn   = optional(string)
  }))
  sensitive   = true
  description = <<-EOT
    Map of secrets, each key will be the name. Set one of these per secret:
    - `value`: creates a secret with this value. The value is not stored in state, only a short hash of it that triggers an update when the value changes. It can appear in a saved plan file.
    - `value_wo_version`: creates a secret with the value from `secret_values_wo` under the same key, which is stored in neither state nor plan files. Raise the number to write a changed value.
    - `value_from_arn`: adds the arn of an existing secret to the outputs.
    Creating a secret requires `kms_key_id`.
  EOT
  default     = {}

  validation {
    condition = alltrue([
      for key, value in var.secrets : contains(keys(value), "value") || contains(keys(value), "value_from_arn")
    ])
    error_message = "value or value_from_arn must be set for each secret"
  }

  validation {
    condition = alltrue([
      for key, value in var.secrets : value.value != null && value.value_from_arn != null ? false : true
    ])
    error_message = "value and value_from_arn cannot be set at the same time"
  }

  validation {
    condition = alltrue([
      for key, value in var.secrets :
      value.value_wo_version == null ? true : value.value == null && value.value_from_arn == null
    ])
    error_message = "value_wo_version cannot be combined with value or value_from_arn"
  }

  validation {
    condition = alltrue([
      for key, value in var.secrets :
      value.value_from_arn == null ? true :
      length(regexall("^arn:aws:secretsmanager:[a-zA-Z0-9-]+:[0-9]{12}:secret:[a-zA-Z0-9-_/!]+-[a-zA-Z0-9]{6}$", value.value_from_arn)) > 0
    ])
    error_message = "The value_from_arn must be a valid Secrets Manager ARN with format: arn:aws:secretsmanager:region:account-id:secret:secret-name-suffix"
  }
}

variable "secret_values_wo" {
  type        = map(string)
  ephemeral   = true
  sensitive   = true
  description = "Values for the secrets that set `value_wo_version`, by the same key. Ephemeral: never stored in state or plan files, so the value must be available in every plan and apply, including the apply of a saved plan."
  default     = {}

  validation {
    condition = alltrue([
      for key, value in var.secrets :
      value.value_wo_version == null ? true : try(var.secret_values_wo[key], null) != null
    ])
    error_message = "Every secret with value_wo_version needs a value under the same key in secret_values_wo"
  }

  validation {
    condition = alltrue([
      for key in keys(var.secret_values_wo) : try(var.secrets[key].value_wo_version, null) != null
    ])
    error_message = "Every key in secret_values_wo needs an entry in secrets with value_wo_version set"
  }
}

variable "path_tags" {
  type        = map(string)
  default     = {}
  description = "Additional tags for appending to the context and label tags for the path"
}

variable "parameters" {
  type = map(
    object({
      data_type        = optional(string, "text")
      description      = optional(string)
      sensitive        = optional(bool, false)
      tier             = optional(string, "Advanced")
      value            = optional(string)
      value_wo_version = optional(number)
      value_from_arn   = optional(string)
    })
  )
  description = <<-EOT
    Map of parameters, each key will be the name. Set one of these per parameter:
    - `value`: creates a parameter with this value. For an encrypted parameter (`sensitive = true`, or data_type `aws:ssm:integration`) the value is not stored in state, only a short hash that triggers an update when the value changes. It can appear in a saved plan file.
    - `value_wo_version`: creates an encrypted parameter with the value from `parameter_values_wo` under the same key, which is stored in neither state nor plan files. Raise the number to write a changed value.
    - `value_from_arn`: adds the arn of an existing parameter to the outputs.
    A parameter with `sensitive = true` requires `kms_key_id`.
  EOT
  default     = {}

  validation {
    condition = alltrue([
      for key, value in var.parameters : value.value != null || value.value_wo_version != null || value.value_from_arn != null
    ])
    error_message = "One of value, value_wo_version or value_from_arn must be set for each parameter"
  }

  validation {
    condition = alltrue([
      for key, value in var.parameters : (value.value != null && value.value_from_arn != null) ? false : true
    ])
    error_message = "value and value_from_arn cannot be set at the same time for a parameter"
  }

  validation {
    condition = alltrue([
      for key, value in var.parameters :
      value.value_wo_version == null ? true : value.value == null && value.value_from_arn == null
    ])
    error_message = "value_wo_version cannot be combined with value or value_from_arn for a parameter"
  }

  validation {
    condition = alltrue([
      for key, value in var.parameters :
      value.value_wo_version == null ? true : value.sensitive || value.data_type == "aws:ssm:integration"
    ])
    error_message = "value_wo_version is only for encrypted parameters: set sensitive = true, or use value"
  }

  validation {
    condition = alltrue([
      for key, value in var.parameters :
      value.sensitive || value.data_type == "aws:ssm:integration" ? value.value != "" : true
    ])
    error_message = "The value of an encrypted parameter cannot be empty"
  }

  validation {
    condition = alltrue([
      for key, value in var.parameters :
      value.value_from_arn == null ? true :
      length(regexall("^arn:aws:ssm:[a-zA-Z0-9-]+:[0-9]{12}:parameter/[a-zA-Z0-9-_/]+$", value.value_from_arn)) > 0
    ])
    error_message = "The value_from_arn must be a valid SSM parameter ARN with format: arn:aws:ssm:region:account-id:parameter/parameter-name"
  }

  validation {
    condition = alltrue([
      for key, value in var.parameters :
      contains(["text", "aws:ec2:image", "aws:ssm:integration"], value.data_type)
    ])
    error_message = "data_type must be one of: text, aws:ec2:image, aws:ssm:integration"
  }

  validation {
    condition = alltrue([
      for key, value in var.parameters :
      contains(["Standard", "Advanced", "Intelligent-Tiering"], value.tier)
    ])
    error_message = "tier must be one of: Standard, Advanced, Intelligent-Tiering"
  }
}

variable "parameter_values_wo" {
  type        = map(string)
  ephemeral   = true
  sensitive   = true
  description = "Values for the parameters that set `value_wo_version`, by the same key. Ephemeral: never stored in state or plan files, so the value must be available in every plan and apply, including the apply of a saved plan."
  default     = {}

  validation {
    condition = alltrue([
      for key, value in var.parameters :
      # With an empty value the provider no longer treats the parameter as write-only,
      # and its next read puts the real value in state
      value.value_wo_version == null ? true : try(length(var.parameter_values_wo[key]) > 0, false)
    ])
    error_message = "Every parameter with value_wo_version needs a value that is not empty under the same key in parameter_values_wo"
  }

  validation {
    condition = alltrue([
      for key in keys(var.parameter_values_wo) : try(var.parameters[key].value_wo_version, null) != null
    ])
    error_message = "Every key in parameter_values_wo needs an entry in parameters with value_wo_version set"
  }
}
