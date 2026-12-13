# Forwarded into the tags module for the DeployedBranch / DeployedRepo tags. Empty when run locally.
variable "deployed_branch" {
  description = "Git branch the deployment came from, for the DeployedBranch tag."
  type        = string
  default     = ""
}

variable "deployed_repo" {
  description = "Repository URL the deployment came from, for the DeployedRepo tag."
  type        = string
  default     = ""
}

variable "gateway_bypass" {
  description = "DNS host names whose traffic should not go through the gateway."
  type        = list(string)
  default     = ["intranet.contoso.com"]
}

variable "loc" {
  description = "Outfix: short Azure region code used in resource names (for example uks)."
  type        = string
  default     = "uks"
}

variable "machine_ids" {
  description = "Resource ids of Azure Arc-enabled servers already connected, to associate with the gateway."
  type        = set(string)
  default     = []
}

variable "regions" {
  description = "Map of short region codes to Azure region slugs."
  type        = map(string)
  default = {
    uks = "uksouth"
    ukw = "ukwest"
    eus = "eastus"
    euw = "westeurope"
  }
}

variable "short" {
  description = "Infix: short product code used in resource names."
  type        = string
  default     = "ldo"
}
