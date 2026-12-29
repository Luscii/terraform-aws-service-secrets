variable "kms_key_id" {
  type        = string
  description = "ID, ARN or alias of an existing KMS key. It can't be created in the same configuration, because the module needs to know it during the plan."
}

variable "attio_api_key" {
  type        = string
  ephemeral   = true
  sensitive   = true
  description = "API key for Attio, for example from TF_VAR_attio_api_key. Needed in every plan and apply."
}

variable "session_secret" {
  type        = string
  sensitive   = true
  description = "Secret that signs the session cookies"
}

variable "smtp_url" {
  type        = string
  ephemeral   = true
  sensitive   = true
  description = "Mail server URL with credentials, for example from TF_VAR_smtp_url. Needed in every plan and apply."
}
