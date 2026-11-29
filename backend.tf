   terraform {
     backend "s3" {
       bucket       = "fyp-state-store"
       key          = "webapp/terraform.tfstate"
       region       = "us-east-1"
       encrypt      = true
       use_lockfile = true
     }
   }