<!--
  Header for the complete example README. Edit this file, then run `just docs`
  (or ./Sort-LdoTerraform.ps1 -IncludeExamples) to regenerate the section between the markers.
  The example's main.tf is embedded into the README automatically (see .terraform-docs.yml).
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="200">
    </picture>
  </a>
</div>

# Complete example

The fuller surface of the module: the gateway with its type, features, a bypass list and
timeouts, and the association of servers that are already connected. `machine_ids` is empty by default, because the
self-test has no Arc-enabled servers. To move servers onto the gateway, give their resource ids:

```hcl
machine_ids = [
  "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-arc-uks-prd-001/providers/Microsoft.HybridCompute/machines/web01",
]
```

Servers on agent 1.51 or later switch to the gateway on their own. Older agents also need
`azcmagent config set connection.type gateway` on the server. Removing a server from the list
clears its association, so set it to `azcmagent config set connection.type direct` first if it is
to stay connected (see the module README).

The environment comes from the Terraform workspace (`terraform.workspace`), not a variable. Run it
with `just e2e complete`, which applies the stack then always destroys it.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
