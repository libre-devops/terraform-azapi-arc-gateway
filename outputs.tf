output "endpoint" {
  description = "The gateway's endpoint as ARM reports it (properties.gatewayEndpoint), of the form `<prefix>.gw.arc.azure.com`. Allow it through the firewall or proxy with the other URLs the README lists."
  value       = local.endpoint
}

output "endpoint_fqdn" {
  description = "The host name in endpoint, in lower case and without any scheme or path, ready for a firewall or proxy allow list."
  value       = local.endpoint_fqdn
}

output "id" {
  description = "Resource id of the Arc gateway: the value for azcmagent connect --gateway-id, the Ansible role's azure_arc_gateway_id and the Puppet module's azure_arc::gateway_id."
  value       = azapi_resource.this.id
}

output "machine_association_ids" {
  description = "Map of each machine id in machine_ids, as given, to the id of its settings resource that holds the association (`<machine id>/providers/Microsoft.HybridCompute/settings/default`)."
  value       = { for k, a in azapi_update_resource.machine_association : local.machines[k] => a.id }
}

output "name" {
  description = "Name of the Arc gateway."
  value       = azapi_resource.this.name
}
