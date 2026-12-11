variable "prefix" {
  description = "Short name used in resource names."
  type        = string
  default     = "lab01"
}

variable "environment" {
  description = "Environment name used in resource names."
  type        = string
  default     = "dev"
}

variable "location" {
  description = "Azure region."
  type        = string
  default     = "southeastasia"
}

variable "admin_source_prefix" {
  description = "The only network allowed to reach SSH/RDP (Azure Bastion subnet by default)."
  type        = string
  default     = "10.0.255.0/26"
}

variable "log_retention_days" {
  description = "Flow log retention. MAS TRM Guidelines expect logs kept long enough for investigation; 90 days is the scanner baseline."
  type        = number
  default     = 90

  validation {
    condition     = var.log_retention_days >= 90
    error_message = "Keep flow logs for at least 90 days."
  }
}

variable "key_expiry" {
  description = "Expiry date for the customer-managed key and lab secret (RFC 3339)."
  type        = string
  default     = "2027-12-31T00:00:00Z"
}
