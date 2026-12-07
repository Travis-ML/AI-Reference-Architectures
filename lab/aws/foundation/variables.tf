variable "region" {
  type        = string
  description = "The single lab region (G-1). Must offer the nested-virtualization families for RA-04 and RA-11."
}

variable "owner" {
  type        = string
  description = "Value of the tml:owner tag. A role name, not a person's email (A-3)."
  default     = "tml-lab"
}

variable "alert_email" {
  type        = string
  description = "Address for budget, anomaly, nightly-stop, reaper, and detective alerts. Confirm the SNS subscription email after the first apply."
}

variable "evidence_retention_days" {
  type        = number
  description = "Object lock default retention for the evidence bucket, in days. Travis chooses; record the value in blueprint §3.3. Governance mode."
  validation {
    condition     = var.evidence_retention_days >= 1
    error_message = "Retention must be at least one day."
  }
}

variable "nightly_stop_cron" {
  type        = string
  description = "EventBridge Scheduler expression for the nightly stop, e.g. cron(0 21 * * ? *). Travis chooses."
}

variable "timezone" {
  type        = string
  description = "IANA time zone for nightly_stop_cron."
}

variable "reaper_rate" {
  type        = string
  description = "How often the reaper checks tml:expires, as a Scheduler rate or cron expression."
  default     = "rate(1 hour)"
}

variable "budget_monthly_usd" {
  type        = number
  description = "Monthly cost budget for the lab account. null skips the budget, for when budgets need the employer's cloud team. Travis chooses the amount."
  default     = null
}

variable "budget_alert_percentages" {
  type        = list(number)
  description = "Actual-spend email alert thresholds, as percentages of the budget."
  default     = [50, 80, 100]
}

variable "budget_brake_percentage" {
  type        = number
  description = "Actual-spend percentage at which the brake fires: all lab instances stop and applies are refused."
  default     = 100
}

variable "cost_allocation_tag_active" {
  type        = bool
  description = "Set true only once tml:owner shows as an active cost allocation tag (Billing, Cost allocation tags; activated from the organization's management account). true filters the budget and anomaly monitor to lab spend and enables the brake. false: both see the whole account and the brake does not exist, so non-lab spend cannot stop the lab."
  default     = false
}

variable "anomaly_alert_usd" {
  type        = number
  description = "Cost Anomaly Detection alert threshold on absolute impact. null skips anomaly detection."
  default     = null
}

variable "enable_cloudtrail" {
  type        = bool
  description = "Create the lab's own write-only trail into the logs bucket. True for the employer-provided account: the organization trail records the account but the lab cannot read it, so it is no use as evidence."
  default     = true
}
