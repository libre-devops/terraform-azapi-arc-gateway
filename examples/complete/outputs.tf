output "endpoint" {
  description = "The gateway's endpoint as ARM reports it."
  value       = module.arc_gateway.endpoint
}

output "endpoint_fqdn" {
  description = "The gateway's host name, to allow through the firewall or proxy."
  value       = module.arc_gateway.endpoint_fqdn
}

output "gateway_id" {
  description = "Resource id of the Arc gateway: azcmagent connect --gateway-id, the Ansible role's azure_arc_gateway_id, the Puppet module's azure_arc::gateway_id."
  value       = module.arc_gateway.id
}

output "machine_association_ids" {
  description = "Map of each associated machine id to its settings resource id."
  value       = module.arc_gateway.machine_association_ids
}
