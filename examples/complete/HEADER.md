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

The settings of one application under `/<short>/<workspace>/app/`: a plain `String`, a `StringList`,
and a `SecureString` under a key of your own whose value never touches state. The role of the
application, for EC2, can read the three of them and nothing else. The environment comes from the
Terraform workspace (`terraform.workspace`), not a variable. Run it with `just e2e complete`, which
applies the stack then always destroys it.

The parameters and the role have no charge. The KMS key costs about a dollar a month, by the hour,
and stays pending deletion for 7 days after a destroy, which costs nothing. AWS asks for 30 seconds
between deleting a parameter and making one with the same name, so wait before you run it again.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
