# AWS prod: load balancer + auto scaling up to 2 servers (like Azure B1+)
environment      = "prod"
region           = "us-east-2"
instance_type    = "t3.small"
environment_type = "LoadBalanced"
max_instances    = 2
