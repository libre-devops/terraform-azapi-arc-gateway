# Plan-time tests with a mocked azapi provider: no cloud, no credentials.
#   terraform init -backend=false && terraform test
#
# They pin the pass-ids interface, the gateway body, the machine associations and their clearing on
# destroy, the api-version variables, the checks, and every input validation. azapi still validates
# the gateway's type and body against its embedded schema, so these runs also prove the default
# api-version is one the installed azapi knows.
#
# override_during = plan makes the mocked values available at plan, so the check blocks see known
# values. Needs Terraform 1.11 or later to run; consuming the module does not.

mock_provider "azapi" {
  override_during = plan

  mock_resource "azapi_resource" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.HybridCompute/gateways/arcgw-ldo-uks-tst-001"
      output = {
        gateway_endpoint   = "https://example0000.gw.arc.azure.com"
        provisioning_state = "Succeeded"
      }
    }
  }

  mock_resource "azapi_update_resource" {
    defaults = {
      id     = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-arc-uks-tst-001/providers/Microsoft.HybridCompute/machines/web01/providers/Microsoft.HybridCompute/settings/default"
      output = {}
    }
  }

  mock_resource "azapi_resource_action" {
    defaults = {
      id     = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-arc-uks-tst-001/providers/Microsoft.HybridCompute/machines/web01/providers/Microsoft.HybridCompute/settings/default"
      output = {}
    }
  }
}

variables {
  name              = "arcgw-ldo-uks-tst-001"
  resource_group_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001"
  location          = "uksouth"
  tags              = { environment = "tst" }
}

# --- the gateway -----------------------------------------------------------------------------

run "gateway_follows_the_pass_ids_standard" {
  command = plan

  assert {
    condition     = azapi_resource.this.type == "Microsoft.HybridCompute/gateways@2026-09-01"
    error_message = "The gateway should use Microsoft.HybridCompute/gateways at the default api-version."
  }

  assert {
    condition     = azapi_resource.this.parent_id == var.resource_group_id && azapi_resource.this.name == "arcgw-ldo-uks-tst-001"
    error_message = "The gateway should be created in the resource group passed by id, with the name given."
  }

  assert {
    condition     = azapi_resource.this.location == "uksouth" && azapi_resource.this.tags["environment"] == "tst"
    error_message = "location and tags should be passed through."
  }

  assert {
    condition     = azapi_resource.this.schema_validation_enabled
    error_message = "Schema validation should be on by default."
  }
}

run "the_default_body_is_public_with_every_feature" {
  command = plan

  assert {
    condition     = jsonencode(azapi_resource.this.body) == jsonencode({ properties = { allowedFeatures = ["*"], gatewayType = "Public" } })
    error_message = "By default the body should be gatewayType Public and allowedFeatures [\"*\"], with no gatewayBypass."
  }

  assert {
    condition     = azapi_resource.this.response_export_values == { gateway_endpoint = "properties.gatewayEndpoint", provisioning_state = "properties.provisioningState" }
    error_message = "The gateway should export its endpoint and provisioning state."
  }
}

run "nothing_is_associated_by_default" {
  command = plan

  assert {
    condition     = length(azapi_update_resource.machine_association) == 0 && length(azapi_resource_action.machine_disassociation) == 0
    error_message = "Without machine_ids no machine settings should be touched."
  }

  assert {
    condition     = output.machine_association_ids == {}
    error_message = "machine_association_ids should be empty without machines."
  }
}

run "outputs_carry_the_id_and_endpoint" {
  command = plan

  assert {
    condition     = output.id == "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.HybridCompute/gateways/arcgw-ldo-uks-tst-001"
    error_message = "id should be the gateway's resource id, the value azcmagent connect --gateway-id takes."
  }

  assert {
    condition     = output.name == "arcgw-ldo-uks-tst-001"
    error_message = "name should be output."
  }

  assert {
    condition     = output.endpoint == "https://example0000.gw.arc.azure.com" && output.endpoint_fqdn == "example0000.gw.arc.azure.com"
    error_message = "endpoint should be passed through as ARM reports it, and endpoint_fqdn should be its host."
  }
}

run "endpoint_fqdn_also_reads_a_bare_host_name" {
  command = plan

  override_resource {
    target          = azapi_resource.this
    override_during = plan
    values = {
      output = {
        gateway_endpoint   = "Example0000.GW.arc.azure.com"
        provisioning_state = "Succeeded"
      }
    }
  }

  assert {
    condition     = output.endpoint_fqdn == "example0000.gw.arc.azure.com"
    error_message = "A host name with no scheme should come out as it is, in lower case."
  }
}

run "display_name_regions_are_normalised" {
  command = plan

  variables {
    location = "UK South"
  }

  assert {
    condition     = azapi_resource.this.location == "uksouth"
    error_message = "A display name such as UK South should become uksouth."
  }
}

run "features_and_bypass_are_sent_in_the_apis_field_names" {
  command = plan

  variables {
    allowed_features = ["*"]
    gateway_bypass   = ["intranet.contoso.com", "build.example.com"]
  }

  assert {
    condition = jsonencode(azapi_resource.this.body) == jsonencode({
      properties = {
        allowedFeatures = ["*"]
        gatewayBypass   = ["intranet.contoso.com", "build.example.com"]
        gatewayType     = "Public"
      }
    })
    error_message = "gateway_bypass should be sent as gatewayBypass, in the order given."
  }
}

run "an_empty_bypass_list_is_sent" {
  command = plan

  variables {
    gateway_bypass = []
  }

  assert {
    condition     = jsonencode(azapi_resource.this.body.properties.gatewayBypass) == "[]"
    error_message = "gateway_bypass = [] should send an empty list, unlike null, which leaves the property out."
  }
}

run "api_versions_are_variables" {
  command = plan

  variables {
    gateway_api_version       = "2026-12-01"
    settings_api_version      = "2026-12-01"
    schema_validation_enabled = false
    machine_ids               = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-arc-uks-tst-001/providers/Microsoft.HybridCompute/machines/web01"]
  }

  assert {
    condition     = azapi_resource.this.type == "Microsoft.HybridCompute/gateways@2026-12-01" && !azapi_resource.this.schema_validation_enabled
    error_message = "gateway_api_version should set the gateway's api-version, and schema_validation_enabled = false should reach it."
  }

  assert {
    condition = alltrue(concat(
      [for a in values(azapi_update_resource.machine_association) : a.type == "Microsoft.HybridCompute/settings@2026-12-01"],
      [for a in values(azapi_resource_action.machine_disassociation) : a.type == "Microsoft.HybridCompute/settings@2026-12-01"],
    ))
    error_message = "settings_api_version should set the api-version of the association and its clearing."
  }
}

run "an_older_ga_api_version_validates_without_bypass" {
  command = plan

  variables {
    gateway_api_version = "2025-01-13"
  }

  assert {
    condition     = azapi_resource.this.type == "Microsoft.HybridCompute/gateways@2025-01-13" && !can(azapi_resource.this.body.properties.gatewayBypass)
    error_message = "With gateway_bypass null the body should suit api-versions from before gatewayBypass existed."
  }
}

run "retries_cover_throttling_by_default" {
  command = plan

  variables {
    machine_ids = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-arc-uks-tst-001/providers/Microsoft.HybridCompute/machines/web01"]
  }

  assert {
    condition     = contains(azapi_resource.this.retry.error_message_regex, "(?i)too many requests")
    error_message = "The gateway should retry when throttled."
  }

  assert {
    condition = alltrue(concat(
      [for a in values(azapi_update_resource.machine_association) : contains(a.retry.error_message_regex, "(?i)AnotherOperationInProgress")],
      [for a in values(azapi_resource_action.machine_disassociation) : contains(a.retry.error_message_regex, "(?i)AnotherOperationInProgress")],
    ))
    error_message = "The association and its clearing should retry the same errors as the gateway."
  }
}

run "retries_can_be_turned_off" {
  command = plan

  variables {
    retry_error_message_regex = null
  }

  assert {
    condition     = azapi_resource.this.retry == null
    error_message = "retry_error_message_regex = null should leave azapi's retry unset."
  }
}

run "timeouts_reach_every_resource" {
  command = plan

  variables {
    timeouts    = { create = "45m", delete = "15m" }
    machine_ids = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-arc-uks-tst-001/providers/Microsoft.HybridCompute/machines/web01"]
  }

  assert {
    condition     = azapi_resource.this.timeouts.create == "45m" && azapi_resource.this.timeouts.delete == "15m" && azapi_resource.this.timeouts.read == null
    error_message = "timeouts should reach the gateway, with unset keys left to azapi."
  }

  assert {
    condition = alltrue(concat(
      [for a in values(azapi_update_resource.machine_association) : a.timeouts.create == "45m"],
      [for a in values(azapi_resource_action.machine_disassociation) : a.timeouts.delete == "15m"],
    ))
    error_message = "timeouts should reach the association and its clearing."
  }
}

# --- machine associations --------------------------------------------------------------------

run "each_machine_is_associated_through_its_settings_resource" {
  command = plan

  variables {
    machine_ids = [
      "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-arc-uks-tst-001/providers/Microsoft.HybridCompute/machines/web01",
      "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-arc-ukw-tst-001/providers/Microsoft.HybridCompute/machines/db01",
    ]
  }

  assert {
    condition     = length(azapi_update_resource.machine_association) == 2 && length(azapi_resource_action.machine_disassociation) == 2
    error_message = "Each machine should get one association and one clearing action, across subscriptions too."
  }

  assert {
    condition     = azapi_update_resource.machine_association["/subscriptions/00000000-0000-0000-0000-000000000000/resourcegroups/rg-arc-uks-tst-001/providers/microsoft.hybridcompute/machines/web01"].resource_id == "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-arc-uks-tst-001/providers/Microsoft.HybridCompute/machines/web01/providers/Microsoft.HybridCompute/settings/default"
    error_message = "The association should target the machine's settings extension resource, named default, keyed by the machine id in lower case."
  }

  assert {
    condition     = azapi_update_resource.machine_association["/subscriptions/00000000-0000-0000-0000-000000000001/resourcegroups/rg-arc-ukw-tst-001/providers/microsoft.hybridcompute/machines/db01"].type == "Microsoft.HybridCompute/settings@2026-09-01"
    error_message = "The association should use Microsoft.HybridCompute/settings at the default api-version."
  }

  assert {
    condition = alltrue([
      for a in values(azapi_update_resource.machine_association) :
      jsonencode(a.body) == jsonencode({ properties = { gatewayProperties = { gatewayResourceId = azapi_resource.this.id } } })
    ])
    error_message = "The association body should put the gateway's id at properties.gatewayProperties.gatewayResourceId and nothing else."
  }

  assert {
    condition     = alltrue([for a in values(azapi_update_resource.machine_association) : a.ignore_casing])
    error_message = "The association should ignore casing, since its only value is an ARM id."
  }

  assert {
    condition     = alltrue([for a in values(azapi_update_resource.machine_association) : !a.ignore_missing_property])
    error_message = "The association should not ignore a missing gateway id, so one cleared in the portal shows as drift."
  }

  assert {
    condition = keys(output.machine_association_ids) == [
      "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-arc-uks-tst-001/providers/Microsoft.HybridCompute/machines/web01",
      "/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-arc-ukw-tst-001/providers/Microsoft.HybridCompute/machines/db01",
    ]
    error_message = "machine_association_ids should be keyed by each machine id as given."
  }

  assert {
    condition     = output.machine_association_ids["/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups/rg-arc-ukw-tst-001/providers/Microsoft.HybridCompute/machines/db01"] == azapi_update_resource.machine_association["/subscriptions/00000000-0000-0000-0000-000000000001/resourcegroups/rg-arc-ukw-tst-001/providers/microsoft.hybridcompute/machines/db01"].id
    error_message = "machine_association_ids should carry each association's id."
  }
}

run "removing_a_machine_clears_its_association_by_default" {
  command = plan

  variables {
    machine_ids = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-arc-uks-tst-001/providers/Microsoft.HybridCompute/machines/web01"]
  }

  assert {
    condition = alltrue([
      for a in values(azapi_resource_action.machine_disassociation) :
      a.when == "destroy" && a.method == "PUT" && jsonencode(a.body) == jsonencode({ properties = { gatewayProperties = { gatewayResourceId = null } } })
    ])
    error_message = "On destroy the clearing action should PUT the settings back with gatewayResourceId null."
  }

  assert {
    condition     = azapi_resource_action.machine_disassociation["/subscriptions/00000000-0000-0000-0000-000000000000/resourcegroups/rg-arc-uks-tst-001/providers/microsoft.hybridcompute/machines/web01"].resource_id == "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-arc-uks-tst-001/providers/Microsoft.HybridCompute/machines/web01/providers/Microsoft.HybridCompute/settings/default"
    error_message = "The clearing action should target the same settings resource as the association."
  }

  assert {
    condition     = alltrue([for a in values(azapi_resource_action.machine_disassociation) : a.ignore_not_found])
    error_message = "A machine deleted in the meantime should not block the destroy."
  }
}

run "disassociate_on_destroy_off_only_reads" {
  command = plan

  variables {
    disassociate_on_destroy = false
    machine_ids             = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-arc-uks-tst-001/providers/Microsoft.HybridCompute/machines/web01"]
  }

  assert {
    condition     = alltrue([for a in values(azapi_resource_action.machine_disassociation) : a.when == "destroy" && a.method == "GET" && a.body == null])
    error_message = "With disassociate_on_destroy = false the destroy-time action should only read the settings."
  }

  assert {
    condition     = length(azapi_update_resource.machine_association) == 1
    error_message = "Turning the clearing off should not change the association itself."
  }
}

run "a_machine_keeps_its_key_whatever_the_casing" {
  command = plan

  variables {
    machine_ids = ["/SUBSCRIPTIONS/00000000-0000-0000-0000-000000000000/resourcegroups/RG-ARC-UKS-TST-001/providers/microsoft.hybridcompute/machines/Web01"]
  }

  assert {
    condition     = keys(azapi_update_resource.machine_association) == ["/subscriptions/00000000-0000-0000-0000-000000000000/resourcegroups/rg-arc-uks-tst-001/providers/microsoft.hybridcompute/machines/web01"]
    error_message = "The key should be the machine id in lower case, so a change of casing is not a different machine."
  }

  assert {
    condition     = values(azapi_update_resource.machine_association)[0].resource_id == "/SUBSCRIPTIONS/00000000-0000-0000-0000-000000000000/resourcegroups/RG-ARC-UKS-TST-001/providers/microsoft.hybridcompute/machines/Web01/providers/Microsoft.HybridCompute/settings/default"
    error_message = "The machine id should be used as given in the settings id."
  }
}

# --- checks ----------------------------------------------------------------------------------

run "warns_when_the_gateway_did_not_finish_provisioning" {
  command = plan

  override_resource {
    target          = azapi_resource.this
    override_during = plan
    values = {
      output = {
        gateway_endpoint   = "https://example0000.gw.arc.azure.com"
        provisioning_state = "Failed"
      }
    }
  }

  expect_failures = [check.gateway_provisioned]
}

run "warns_when_arm_reports_no_endpoint" {
  command = plan

  override_resource {
    target          = azapi_resource.this
    override_during = plan
    values = {
      output = {
        gateway_endpoint   = null
        provisioning_state = "Succeeded"
      }
    }
  }

  expect_failures = [check.gateway_endpoint_reported]
}

run "warns_past_the_planning_rule_of_2000_machines" {
  command = plan

  variables {
    # range() stops at 1,024 values, so 3 x 667 = 2,001 machines.
    machine_ids = flatten([for a in range(3) : [for b in range(667) : format("/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-arc-uks-tst-001/providers/Microsoft.HybridCompute/machines/vm%d-%03d", a, b)]])
  }

  expect_failures = [check.machines_within_planning_rule]
}

# --- validations -----------------------------------------------------------------------------

run "name_must_fit_the_apis_pattern" {
  command = plan

  variables {
    name = "arc gateway"
  }

  expect_failures = [var.name]
}

run "name_must_not_contain_a_slash" {
  command = plan

  variables {
    name = "arcgw/001"
  }

  expect_failures = [var.name]
}

run "resource_group_id_must_be_a_resource_group" {
  command = plan

  variables {
    resource_group_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Storage/storageAccounts/stexample"
  }

  expect_failures = [var.resource_group_id]
}

run "resource_group_id_needs_a_subscription_guid" {
  command = plan

  variables {
    resource_group_id = "/subscriptions/my-subscription/resourceGroups/rg-ldo-uks-tst-001"
  }

  expect_failures = [var.resource_group_id]
}

run "location_must_be_a_region_name" {
  command = plan

  variables {
    location = "uk-south"
  }

  expect_failures = [var.location]
}

run "gateway_type_must_be_public" {
  command = plan

  variables {
    gateway_type = "Private"
  }

  expect_failures = [var.gateway_type]
}

run "allowed_features_must_not_be_empty" {
  command = plan

  variables {
    allowed_features = []
  }

  expect_failures = [var.allowed_features]
}

run "allowed_features_must_not_carry_spaces" {
  command = plan

  variables {
    allowed_features = [" * "]
  }

  expect_failures = [var.allowed_features]
}

run "allowed_features_must_not_repeat" {
  command = plan

  variables {
    allowed_features = ["*", "*"]
  }

  expect_failures = [var.allowed_features]
}

run "bypass_entries_must_be_host_names_not_urls" {
  command = plan

  variables {
    gateway_bypass = ["https://intranet.contoso.com"]
  }

  expect_failures = [var.gateway_bypass]
}

run "bypass_entries_must_not_be_wildcards" {
  command = plan

  variables {
    gateway_bypass = ["*.contoso.com"]
  }

  expect_failures = [var.gateway_bypass]
}

run "bypass_labels_must_not_pass_63_characters" {
  command = plan

  variables {
    gateway_bypass = ["${join("", [for i in range(64) : "a"])}.contoso.com"]
  }

  expect_failures = [var.gateway_bypass]
}

run "bypass_entries_must_not_repeat_in_any_case" {
  command = plan

  variables {
    gateway_bypass = ["Intranet.contoso.com", "intranet.CONTOSO.com"]
  }

  expect_failures = [var.gateway_bypass]
}

run "bypass_needs_an_api_version_that_has_it" {
  command = plan

  variables {
    gateway_api_version       = "2025-01-13"
    gateway_bypass            = ["intranet.contoso.com"]
    schema_validation_enabled = false
  }

  expect_failures = [var.gateway_bypass]
}

run "bypass_is_accepted_on_the_first_preview_that_has_it" {
  command = plan

  variables {
    gateway_api_version = "2026-06-04-preview"
    gateway_bypass      = ["intranet.contoso.com"]
  }

  assert {
    condition     = jsonencode(azapi_resource.this.body.properties.gatewayBypass) == jsonencode(["intranet.contoso.com"])
    error_message = "2026-06-04-preview has gatewayBypass, so it should be sent (and pass azapi's schema)."
  }
}

run "machine_ids_must_be_arc_servers" {
  command = plan

  variables {
    machine_ids = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-arc-uks-tst-001/providers/Microsoft.Compute/virtualMachines/web01"]
  }

  expect_failures = [var.machine_ids]
}

run "machine_ids_must_not_end_in_a_slash" {
  command = plan

  variables {
    machine_ids = ["/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-arc-uks-tst-001/providers/Microsoft.HybridCompute/machines/web01/"]
  }

  expect_failures = [var.machine_ids]
}

run "machine_ids_must_not_name_a_machine_twice_in_any_case" {
  command = plan

  variables {
    machine_ids = [
      "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-arc-uks-tst-001/providers/Microsoft.HybridCompute/machines/web01",
      "/subscriptions/00000000-0000-0000-0000-000000000000/resourcegroups/rg-arc-uks-tst-001/providers/microsoft.hybridcompute/machines/WEB01",
    ]
  }

  expect_failures = [var.machine_ids]
}

run "gateway_api_version_must_be_an_api_version" {
  command = plan

  variables {
    gateway_api_version = "latest"
  }

  expect_failures = [var.gateway_api_version]
}

run "settings_api_version_must_be_an_api_version" {
  command = plan

  variables {
    settings_api_version = "2026-09"
  }

  expect_failures = [var.settings_api_version]
}

run "retry_patterns_must_be_regular_expressions" {
  command = plan

  variables {
    retry_error_message_regex = ["(?i)too many requests", "("]
  }

  expect_failures = [var.retry_error_message_regex]
}

run "timeouts_must_be_durations" {
  command = plan

  variables {
    timeouts = { create = "30 minutes" }
  }

  expect_failures = [var.timeouts]
}
