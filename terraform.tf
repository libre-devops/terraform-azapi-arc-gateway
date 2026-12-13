terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    azapi = {
      source = "Azure/azapi"
      # 2.14.0 is the first release whose embedded schema knows Microsoft.HybridCompute/gateways and
      # Microsoft.HybridCompute/settings at 2026-09-01, the default api-version for both.
      version = ">= 2.14.0, < 3.0.0"
    }
  }
}
