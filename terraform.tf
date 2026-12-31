terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  required_providers {
    # Every argument has been there since 6.0.0. 6.7.0 fixed a plan that failed when a value moved
    # from value to value_wo, and 6.59.0 one that failed for a name such as /log_level.
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.59.0, < 7.0.0"
    }
  }
}
