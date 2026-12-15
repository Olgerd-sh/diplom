terraform {
  required_version = ">= 1.5"

  required_providers {
    yandex = {
      source = "yandex-cloud/yandex"
    }
  }
}



variable "service_account_key_file" {
  description = "Path to YC service account key (not stored in git)"
  type        = string
  default     = null
}

provider "yandex" {
  service_account_key_file = var.service_account_key_file
  cloud_id                 = "---"
  folder_id                = "---"
  zone                     = "ru-central1-a"
}

variable "image_id" {
  description = "Ubuntu image ID"
  type        = string
  default     = "fd8mg6q8ujdpfh58k2bk"
}

#################################################################################
## Network ##### https://cloud.yandex.ru/ru/docs/vpc/operations/network-create ##
#################################################################################
resource "yandex_vpc_network" "network-diplom" {
  name        = "network-diplom"
  description = "Network diplom"
}

###########################################################################################################
## Subnet. Gateway. Route table ###### https://cloud.yandex.ru/ru/docs/vpc/operations/create-nat-gateway ##
###########################################################################################################
resource "yandex_vpc_subnet" "a-subnet-diplom" {
  name           = "a-subnet-diplom"
  v4_cidr_blocks = ["192.168.10.0/24"]
  zone           = "ru-central1-a"
  network_id     = yandex_vpc_network.network-diplom.id
  route_table_id = yandex_vpc_route_table.a-b-subnet-route-table.id
}

resource "yandex_vpc_subnet" "b-subnet-diplom" {
  name           = "b-subnet-diplom"
  v4_cidr_blocks = ["192.168.20.0/24"]
  zone           = "ru-central1-e"
  network_id     = yandex_vpc_network.network-diplom.id
  route_table_id = yandex_vpc_route_table.a-b-subnet-route-table.id
}

resource "yandex_vpc_subnet" "c-subnet-diplom" {
  name           = "c-subnet-diplom"
  v4_cidr_blocks = ["192.168.30.0/24"]
  zone           = "ru-central1-d"
  network_id     = yandex_vpc_network.network-diplom.id
}

resource "yandex_vpc_gateway" "gateway-route-table" {
  name = "gateway-route-table"
  shared_egress_gateway {}
}

resource "yandex_vpc_route_table" "a-b-subnet-route-table" {
  name       = "a-b-subnet-route-table"
  network_id = yandex_vpc_network.network-diplom.id

  static_route {
    destination_prefix = "0.0.0.0/0"
    gateway_id         = yandex_vpc_gateway.gateway-route-table.id
  }
}

########################################################################################
## Security_groups ##### https://cloud.yandex.ru/ru/docs/vpc/concepts/security-groups ##
########################################################################################




resource "yandex_vpc_security_group" "bastion-security-local" {
  name        = "bastion-security-local"
  description = "Common egress to internet and SSH between nodes"
  network_id  = yandex_vpc_network.network-diplom.id

  ingress {
    protocol       = "TCP"
    description    = "IN to 22 port from local subnets"
    v4_cidr_blocks = ["192.168.10.0/24", "192.168.20.0/24", "192.168.30.0/24"]
    port           = 22
  }

  egress {
    protocol       = "TCP"
    description    = "OUT to internet http"
    v4_cidr_blocks = ["0.0.0.0/0"]
    port           = 80
  }

  egress {
    protocol       = "TCP"
    description    = "OUT to internet https"
    v4_cidr_blocks = ["0.0.0.0/0"]
    port           = 443
  }

  egress {
    protocol       = "UDP"
    description    = "OUT to DNS"
    v4_cidr_blocks = ["0.0.0.0/0"]
    port           = 53
  }

  egress {
    protocol       = "TCP"
    description    = "OUT to DNS"
    v4_cidr_blocks = ["0.0.0.0/0"]
    port           = 53
  }
}

resource "yandex_vpc_security_group" "bastion-security" {
  name        = "bastion-security"
  description = "Bastion security to connect to bastion"
  network_id  = yandex_vpc_network.network-diplom.id

  ingress {
    protocol       = "TCP"
    description    = "IN to 22 port from any ip"
    v4_cidr_blocks = ["0.0.0.0/0"]
    port           = 22
  }

  egress {
    protocol       = "ANY"
    description    = "OUT from any ip"
    v4_cidr_blocks = ["0.0.0.0/0"]
    from_port      = 0
    to_port        = 65535
  }
}



resource "yandex_vpc_security_group" "nginx-web-security" {
  name        = "nginx-web-security"
  description = "Nginx-web security"
  network_id  = yandex_vpc_network.network-diplom.id

  ingress {
    protocol       = "TCP"
    description    = "IN to 80 port from any ip"
    v4_cidr_blocks = ["0.0.0.0/0"]
    port           = 80
  }

  
  ingress {
    protocol       = "TCP"
    description    = "IN to 10050 from zabbix server only"
    v4_cidr_blocks = ["192.168.30.0/24"]
    port           = 10050
  }

  
  egress {
    protocol       = "TCP"
    description    = "OUT to elasticsearch 9200 for filebeat"
    v4_cidr_blocks = ["192.168.10.0/24"]
    port           = 9200
  }

  
  egress {
    protocol       = "TCP"
    description    = "OUT to 10051 zabbix server from local"
    v4_cidr_blocks = ["192.168.30.0/24"]
    port           = 10051
  }
}



resource "yandex_vpc_security_group" "zabbix-security" {
  name        = "zabbix-security"
  description = "Zabbix security"
  network_id  = yandex_vpc_network.network-diplom.id

  ingress {
    protocol       = "TCP"
    description    = "IN to 80 port from any ip"
    v4_cidr_blocks = ["0.0.0.0/0"]
    port           = 80
  }

  ingress {
    protocol       = "TCP"
    description    = "IN to 10051 from local ip"
    v4_cidr_blocks = ["192.168.10.0/24", "192.168.20.0/24", "192.168.30.0/24"]
    port           = 10051
  }

  
  egress {
    protocol       = "TCP"
    description    = "OUT to agents: passive checks 10050"
    v4_cidr_blocks = ["192.168.10.0/24", "192.168.20.0/24", "192.168.30.0/24"]
    port           = 10050
  }
}



resource "yandex_vpc_security_group" "elasticsearch-security" {
  name        = "elasticsearch-security"
  description = "Elasticsearch security"
  network_id  = yandex_vpc_network.network-diplom.id

  ingress {
    protocol       = "TCP"
    description    = "IN to 9200 port from local subnets"
    v4_cidr_blocks = ["192.168.10.0/24", "192.168.20.0/24", "192.168.30.0/24"]
    port           = 9200
  }

  ingress {
    protocol       = "TCP"
    description    = "IN to 10050 from zabbix server only"
    v4_cidr_blocks = ["192.168.30.0/24"]
    port           = 10050
  }

  egress {
    protocol       = "TCP"
    description    = "OUT to zabbix server: active agent checks"
    v4_cidr_blocks = ["192.168.30.0/24"]
    port           = 10051
  }
}




resource "yandex_vpc_security_group" "kibana-security" {
  name        = "kibana-security"
  description = "Kibana security"
  network_id  = yandex_vpc_network.network-diplom.id

  ingress {
    protocol       = "TCP"
    description    = "IN to 5601 port from any ip"
    v4_cidr_blocks = ["0.0.0.0/0"]
    port           = 5601
  }

  ingress {
    protocol       = "TCP"
    description    = "IN to 10050 from zabbix server only"
    v4_cidr_blocks = ["192.168.30.0/24"]
    port           = 10050
  }

  egress {
    protocol       = "TCP"
    description    = "OUT to zabbix server: active agent checks"
    v4_cidr_blocks = ["192.168.30.0/24"]
    port           = 10051
  }
}



resource "yandex_vpc_security_group" "filebeat-security" {
  name        = "filebeat-security"
  description = "Filebeat agents (egress rules on source SGs: nginx-web)"
  network_id  = yandex_vpc_network.network-diplom.id
}

################
## Bastion #####
################
resource "yandex_compute_instance" "bastion" {
  name        = "bastion"
  hostname    = "bastion"
  zone        = yandex_vpc_subnet.c-subnet-diplom.zone
  platform_id = "standard-v3"

  resources {
    cores         = 2
    core_fraction = 20
    memory        = 2
  }

  boot_disk {
    initialize_params {
      image_id = var.image_id
      size     = 10
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.c-subnet-diplom.id
    nat                = true
    ipv4               = true
    ip_address         = "192.168.30.3"
    security_group_ids = [yandex_vpc_security_group.bastion-security.id]
  }

  metadata = {
    ssh-keys  = "shablevsky:${file("${path.module}/ssh_key.pub")}"
    user-data = file("${path.module}/meta.yaml")
  }
}

####################
## Nginx-web-1 #####
####################
resource "yandex_compute_instance" "nginx-web-1" {
  name        = "nginx-web-1"
  hostname    = "nginx-web-1"
  zone        = yandex_vpc_subnet.a-subnet-diplom.zone
  platform_id = "standard-v3"

  resources {
    cores         = 2
    core_fraction = 20
    memory        = 2
  }

  boot_disk {
    initialize_params {
      image_id = var.image_id
      size     = 10
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.a-subnet-diplom.id
    ipv4               = true
    ip_address         = "192.168.10.3"
    security_group_ids = [yandex_vpc_security_group.bastion-security-local.id, yandex_vpc_security_group.nginx-web-security.id]
  }

  metadata = {
    ssh-keys  = "shablevsky:${file("${path.module}/ssh_key.pub")}"
    user-data = file("${path.module}/meta.yaml")
  }
}

####################
## Nginx-web-2 #####
####################
resource "yandex_compute_instance" "nginx-web-2" {
  name        = "nginx-web-2"
  hostname    = "nginx-web-2"
  zone        = yandex_vpc_subnet.b-subnet-diplom.zone
  platform_id = "standard-v3"

  resources {
    cores         = 2
    core_fraction = 20
    memory        = 2
  }

  boot_disk {
    initialize_params {
      image_id = var.image_id
      size     = 10
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.b-subnet-diplom.id
    ipv4               = true
    ip_address         = "192.168.20.3"
    security_group_ids = [yandex_vpc_security_group.bastion-security-local.id, yandex_vpc_security_group.nginx-web-security.id]
  }

  metadata = {
    ssh-keys  = "shablevsky:${file("${path.module}/ssh_key.pub")}"
    user-data = file("${path.module}/meta.yaml")
  }
}

#################################################################################################################
## Target group ##### https://cloud.yandex.ru/ru/docs/application-load-balancer/operations/target-group-create ##
#################################################################################################################
resource "yandex_alb_target_group" "nginx-target-group" {
  name = "nginx-target-group"

  target {
    subnet_id  = yandex_vpc_subnet.a-subnet-diplom.id
    ip_address = yandex_compute_instance.nginx-web-1.network_interface.0.ip_address
  }

  target {
    subnet_id  = yandex_vpc_subnet.b-subnet-diplom.id
    ip_address = yandex_compute_instance.nginx-web-2.network_interface.0.ip_address
  }
}

###################################################################################################################
## Backend group ##### https://cloud.yandex.ru/ru/docs/application-load-balancer/operations/backend-group-create ##
###################################################################################################################
resource "yandex_alb_backend_group" "nginx-backend-group" {
  name = "nginx-backend-group"

  session_affinity {
    connection {
      source_ip = false
    }
  }

  http_backend {
    name             = "http-backend"
    weight           = 1
    port             = 80
    target_group_ids = [yandex_alb_target_group.nginx-target-group.id]

    load_balancing_config {
      panic_threshold = 90
    }

    healthcheck {
      timeout             = "10s"
      interval            = "2s"
      healthy_threshold   = 10
      unhealthy_threshold = 15

      http_healthcheck {
        path = "/"
      }
    }
  }
}

###############################################################################################################
## HTTP router ##### https://cloud.yandex.ru/ru/docs/application-load-balancer/operations/http-router-create ##
###############################################################################################################
resource "yandex_alb_http_router" "nginx-tf-router" {
  name = "nginx-tf-router"
}

resource "yandex_alb_virtual_host" "nginx-virtual-host" {
  name           = "nginx-virtual-host"
  http_router_id = yandex_alb_http_router.nginx-tf-router.id

  route {
    name = "nginx-route"

    http_route {
      http_route_action {
        backend_group_id = yandex_alb_backend_group.nginx-backend-group.id
        timeout          = "60s"
      }
    }
  }
}

resource "yandex_vpc_security_group" "alb-security" {
  name        = "alb-security-diplom"
  description = "ALB security: accept HTTP from internet, send to targets"
  network_id  = yandex_vpc_network.network-diplom.id

  ingress {
    protocol       = "TCP"
    description    = "IN to 80 port from any ip"
    v4_cidr_blocks = ["0.0.0.0/0"]
    port           = 80
  }

  ingress {
    protocol       = "ANY"
    description    = "IN from targets: backend replies and health checks"
    v4_cidr_blocks = ["192.168.10.0/24", "192.168.20.0/24", "192.168.30.0/24"]
  }
}

############################################################################################################################################
## Application load balancer ##### https://cloud.yandex.com/ru/docs/application-load-balancer/operations/application-load-balancer-create ##
############################################################################################################################################
resource "yandex_alb_load_balancer" "nginx-balancer" {
  name               = "nginx-balancer"
  network_id         = yandex_vpc_network.network-diplom.id
  security_group_ids = [yandex_vpc_security_group.alb-security.id]

  allocation_policy {
    location {
      zone_id   = yandex_vpc_subnet.c-subnet-diplom.zone
      subnet_id = yandex_vpc_subnet.c-subnet-diplom.id
    }
  }

  listener {
    name = "nginx-listener"

    endpoint {
      address {
        external_ipv4_address {}
      }
      ports = [80]
    }

    http {
      handler {
        http_router_id = yandex_alb_http_router.nginx-tf-router.id
      }
    }
  }
}

###############
## Zabbix #####
###############
resource "yandex_compute_instance" "zabbix" {
  name        = "zabbix"
  hostname    = "zabbix"
  zone        = yandex_vpc_subnet.c-subnet-diplom.zone
  platform_id = "standard-v3"

  resources {
    cores         = 2
    core_fraction = 20
    memory        = 2
  }

  boot_disk {
    initialize_params {
      image_id = var.image_id
      size     = 10
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.c-subnet-diplom.id
    nat                = true
    ipv4               = true
    ip_address         = "192.168.30.4"
    security_group_ids = [yandex_vpc_security_group.bastion-security-local.id, yandex_vpc_security_group.zabbix-security.id]
  }

  metadata = {
    ssh-keys  = "shablevsky:${file("${path.module}/ssh_key.pub")}"
    user-data = file("${path.module}/meta.yaml")
  }
}

######################
## Elasticsearch #####
######################
resource "yandex_compute_instance" "elasticsearch" {
  name        = "elasticsearch"
  hostname    = "elasticsearch"
  zone        = yandex_vpc_subnet.a-subnet-diplom.zone
  platform_id = "standard-v3"

  resources {
    cores         = 2
    core_fraction = 20
    memory        = 4
  }

  boot_disk {
    initialize_params {
      image_id = var.image_id
      size     = 30
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.a-subnet-diplom.id
    ipv4               = true
    ip_address         = "192.168.10.4"
    security_group_ids = [yandex_vpc_security_group.bastion-security-local.id, yandex_vpc_security_group.elasticsearch-security.id]
  }

  metadata = {
    ssh-keys  = "shablevsky:${file("${path.module}/ssh_key.pub")}"
    user-data = file("${path.module}/meta.yaml")
  }
}

###############
## Kibana #####
###############
resource "yandex_compute_instance" "kibana" {
  name        = "kibana"
  hostname    = "kibana"
  zone        = yandex_vpc_subnet.c-subnet-diplom.zone
  platform_id = "standard-v3"

  resources {
    cores         = 2
    core_fraction = 20
    memory        = 2
  }

  boot_disk {
    initialize_params {
      image_id = var.image_id
      size     = 10
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.c-subnet-diplom.id
    nat                = true
    ipv4               = true
    ip_address         = "192.168.30.5"
    security_group_ids = [yandex_vpc_security_group.bastion-security-local.id, yandex_vpc_security_group.kibana-security.id]
  }

  metadata = {
    ssh-keys  = "shablevsky:${file("${path.module}/ssh_key.pub")}"
    user-data = file("${path.module}/meta.yaml")
  }
}

#################################################################################################################
## Snapshot_schedule ##### https://cloud.yandex.ru/ru/docs/compute/operations/snapshot-control/create-schedule ##
#################################################################################################################
resource "yandex_compute_snapshot_schedule" "snapshot-diplom" {
  name = "snapshot-diplom"

  schedule_policy {
    expression = "30 1 * * *"
  }

  snapshot_count = 7

  snapshot_spec {
    description = "Snapshots. Every day at 01:30"
  }

  disk_ids = [
    yandex_compute_instance.bastion.boot_disk.0.disk_id,
    yandex_compute_instance.nginx-web-1.boot_disk.0.disk_id,
    yandex_compute_instance.nginx-web-2.boot_disk.0.disk_id,
    yandex_compute_instance.zabbix.boot_disk.0.disk_id,
    yandex_compute_instance.elasticsearch.boot_disk.0.disk_id,
    yandex_compute_instance.kibana.boot_disk.0.disk_id,
  ]
}

##################################
## Outputs ##### NEW #############
##################################
output "alb_ip" {
  description = "Public IP of application load balancer"
  value = one(flatten([
    for e in yandex_alb_load_balancer.nginx-balancer.listener[*].endpoint :
    [for a in e.address : a.external_ipv4_address[*].address]
  ]))
}

output "bastion_ip" {
  description = "Public IP of bastion host"
  value       = yandex_compute_instance.bastion.network_interface[0].nat_ip_address
}

output "zabbix_ip" {
  description = "Public IP of zabbix server (web UI)"
  value       = yandex_compute_instance.zabbix.network_interface[0].nat_ip_address
}

output "kibana_ip" {
  description = "Public IP of kibana (web UI)"
  value       = yandex_compute_instance.kibana.network_interface[0].nat_ip_address
}
