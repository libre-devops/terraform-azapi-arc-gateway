# check blocks run after every plan and apply and warn, without blocking, when an invariant does not
# hold. Hard failures are the variable validations instead.

# A gateway ARM created but left failed or still running serves no machine.
check "gateway_provisioned" {
  assert {
    condition     = lower(try(coalesce(azapi_resource.this.output.provisioning_state, "Succeeded"), "Succeeded")) == "succeeded"
    error_message = "Arc gateway ${var.name} reports provisioningState ${try(azapi_resource.this.output.provisioning_state, "unknown")}; machines cannot connect through it until it has finished provisioning."
  }
}

# The endpoint is what the firewall or proxy has to allow. Without it the module's main output is
# empty, which is worth knowing about.
check "gateway_endpoint_reported" {
  assert {
    condition     = try(length(trimspace(local.endpoint)) > 0, false)
    error_message = "ARM reported no endpoint (properties.gatewayEndpoint) for Arc gateway ${var.name}. Look it up with az arcgateway list before allowing it through the firewall or proxy (advisory)."
  }
}

# Microsoft's planning rule for servers is about 2,000 per gateway per Azure region. The module only
# sees the machines it associates, not those that joined with --gateway-id, and not their regions,
# so this warns only when the machines it associates alone pass the figure.
check "machines_within_planning_rule" {
  assert {
    condition     = length(var.machine_ids) <= 2000
    error_message = "${length(var.machine_ids)} machines are associated with Arc gateway ${var.name}. Microsoft's planning rule is about 2,000 Arc-enabled servers per gateway per region: spread machines in one region over more gateways (advisory)."
  }
}
