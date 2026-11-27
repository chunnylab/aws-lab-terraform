variable "aws_region" {
  description = "Region for the lab. The lab page pins ap-southeast-1."
  type        = string
  default     = "ap-southeast-1"
}

variable "aws_profile" {
  description = "AWS CLI profile to use. Empty string means the default credential chain."
  type        = string
  default     = ""
}

variable "public_key" {
  description = "Your OpenSSH public key. Generate with ssh-keygen, then paste the contents of the .pub file. (run cat ~/.ssh/[your-public-key].pub)"
  type        = string

  validation {
    condition     = can(regex("^ssh-(rsa|ed25519) ", var.public_key))
    error_message = "public_key must be OpenSSH material starting with ssh-rsa or ssh-ed25519. run cat ~/.ssh/[your-public-key].pub"
  }
}

variable "admin_cidr" {
  description = "Your IP as a /32 CIDR, allowed to SSH to the bastion. Find it with: curl -s https://checkip.amazonaws.com"
  type        = string

  validation {
    condition     = can(cidrhost(var.admin_cidr, 0))
    error_message = "admin_cidr must be a valid IPv4 CIDR, e.g. 203.0.113.5/32."
  }
}

variable "floci_endpoint" {
  description = "Optional Floci local emulator endpoint (e.g. http://100.79.193.71:4566 or http://localhost:4566). Leave empty to use real AWS."
  type        = string
  default     = ""
}

variable "floci_account_id" {
  description = "12-digit Floci account ID used as access_key to isolate this lab's resources from other labs."
  type        = string
  default     = "111111111111"
}

variable "enable_eic_prefix" {
  description = "Attach the AWS EC2 Instance Connect managed prefix list to the bastion SG. Automatically disabled when floci_endpoint is set unless explicitly overridden."
  type        = bool
  default     = null
}
