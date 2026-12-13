# -------------------------------------------------------------------------------------------------
# Azure Arc gateway: one endpoint for Arc-enabled servers to reach Azure through, so a firewall or
# proxy allows a handful of URLs instead of the full Arc list.
#
# azurerm has no resource for either part, so both are azapi:
#
#   azapi_resource         The gateway (Microsoft.HybridCompute/gateways), which ARM creates, updates
#                          and deletes like any tracked resource.
#   azapi_update_resource  Each machine's association with it: the machine's settings resource
#                          (Microsoft.HybridCompute/settings, an extension resource on the machine,
#                          always named "default") with the gateway id at
#                          properties.gatewayProperties.gatewayResourceId. ARM offers GET, PUT and
#                          PATCH on it but no DELETE, and Microsoft's CLI only reads and updates it,
#                          so it is updated in place. Removing a machine from Terraform clears the
#                          association with a
#                          destroy-time PUT instead (var.disassociate_on_destroy), through an
#                          azapi_resource_action.
#
# Machines being onboarded join the gateway when they connect (azcmagent connect --gateway-id, which
# the libre-devops Ansible role and Puppet module both pass). machine_ids is for servers that are
# already connected.
# -------------------------------------------------------------------------------------------------

locals {
  # "UK South" and "uksouth" both validate; ARM wants the latter.
  location = lower(replace(var.location, " ", ""))

  retry = var.retry_error_message_regex == null ? null : { error_message_regex = var.retry_error_message_regex }

  # The gateway in the API's own field names. gatewayBypass is left out when null, so the body also
  # suits api-versions older than 2026-07-15, which do not have it.
  gateway_body = {
    properties = merge(
      {
        gatewayType     = var.gateway_type
        allowedFeatures = var.allowed_features
      },
      var.gateway_bypass == null ? {} : { gatewayBypass = var.gateway_bypass },
    )
  }

  # Machines keyed by their id in lower case, which ARM ids are compared in, so the same machine
  # always has the same key however its id is written. Grouping (the ...) keeps a duplicate from
  # failing here before var.machine_ids' validation can name it.
  machines = { for k, ids in { for id in var.machine_ids : lower(id) => id... } : k => ids[0] }

  # Each machine's settings resource: an extension resource on the machine, always named default.
  machine_settings_ids = { for k, id in local.machines : k => "${id}/providers/Microsoft.HybridCompute/settings/default" }

  # ARM reports the gateway's address as properties.gatewayEndpoint. The REST spec calls it an FQDN
  # but its example is a URL, so the host is taken out of either for firewall and proxy rules.
  endpoint      = try(azapi_resource.this.output.gateway_endpoint, null)
  endpoint_fqdn = try(lower(regex("^(?:[A-Za-z][A-Za-z0-9+.-]*://)?([^/:?#]+)", local.endpoint)[0]), null)
}

resource "azapi_resource" "this" {
  type      = "Microsoft.HybridCompute/gateways@${var.gateway_api_version}"
  name      = var.name
  parent_id = var.resource_group_id
  location  = local.location
  tags      = var.tags
  body      = local.gateway_body

  response_export_values = {
    gateway_endpoint   = "properties.gatewayEndpoint"
    provisioning_state = "properties.provisioningState"
  }

  schema_validation_enabled = var.schema_validation_enabled

  retry = local.retry

  timeouts {
    create = var.timeouts.create
    read   = var.timeouts.read
    update = var.timeouts.update
    delete = var.timeouts.delete
  }
}

# ARM has no DELETE for a machine's settings resource, so this does nothing on destroy: the action
# below clears the association. It reads the settings first and PUTs them back with the gateway id,
# and reads them on every plan, so an association changed in the portal shows as drift.
resource "azapi_update_resource" "machine_association" {
  for_each = local.machine_settings_ids

  type        = "Microsoft.HybridCompute/settings@${var.settings_api_version}"
  resource_id = each.value

  body = {
    properties = {
      gatewayProperties = {
        gatewayResourceId = azapi_resource.this.id
      }
    }
  }

  # The one value in the body is an ARM id, which ARM compares without regard to case, so a
  # different casing in the response is not drift.
  ignore_casing = true

  # azapi's default (true) keeps the configured value when the response has an empty or missing
  # one, which would hide an association cleared in the portal. The body holds no write-only
  # property, so nothing else is lost by turning it off.
  ignore_missing_property = false

  response_export_values = {
    gateway_resource_id = "properties.gatewayProperties.gatewayResourceId"
  }

  retry = local.retry

  timeouts {
    create = var.timeouts.create
    read   = var.timeouts.read
    update = var.timeouts.update
    delete = var.timeouts.delete
  }

  # Within one apply the clearing PUT always runs before the setting PUT for the same machine, so a
  # machine whose instances are replaced ends associated, not cleared.
  depends_on = [azapi_resource_action.machine_disassociation]
}

# On destroy, PUTs the machine's settings back with no gateway, as Learn's removal step with
# `az arcgateway settings update` and a null gateway id does. With disassociate_on_destroy = false it
# only reads them. method and body change in place (azapi stores them without calling Azure), so
# switching the clearing off never fires it. A machine deleted in the meantime has nothing to clear,
# hence ignore_not_found.
#
# It depends on the gateway, so destroying the whole module clears every association before the
# gateway itself is deleted.
resource "azapi_resource_action" "machine_disassociation" {
  for_each = local.machine_settings_ids

  type        = "Microsoft.HybridCompute/settings@${var.settings_api_version}"
  resource_id = each.value
  method      = var.disassociate_on_destroy ? "PUT" : "GET"
  body        = var.disassociate_on_destroy ? { properties = { gatewayProperties = { gatewayResourceId = null } } } : null
  when        = "destroy"

  ignore_not_found = true

  retry = local.retry

  timeouts {
    create = var.timeouts.create
    read   = var.timeouts.read
    update = var.timeouts.update
    delete = var.timeouts.delete
  }

  depends_on = [azapi_resource.this]
}
