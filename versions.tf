terraform {
  # Write-only arguments need 1.11, but 1.11.0 fails to plan one that gets an
  # ephemeral value, and `terraform test` can't mock one before 1.11.4.
  required_version = ">= 1.11.4"

  required_providers {
    aws = {
      source = "hashicorp/aws"
      # secret_string_wo exists since 5.88, but before 6.45 switching a secret
      # from secret_string to secret_string_wo writes a new version, which
      # overwrites a value that was changed outside Terraform. 6.50 also fixes
      # "inconsistent final plan" errors in that switch.
      version = ">= 6.50"
    }
  }
}
