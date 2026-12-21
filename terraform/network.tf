resource "aws_vpc" "main" {
  cidr_block                       = "10.42.0.0/16"
  enable_dns_support               = true
  enable_dns_hostnames             = true
  assign_generated_ipv6_cidr_block = true
}

resource "aws_subnet" "public" {
  vpc_id            = aws_vpc.main.id
  availability_zone = "ap-northeast-1a"
  cidr_block        = "10.42.1.0/24"
  ipv6_cidr_block   = cidrsubnet(aws_vpc.main.ipv6_cidr_block, 8, 0)
}

# resource "aws_subnet" "database" {
#   for_each = {
#     ap-northeast-1a = "10.42.11.0/24"
#     ap-northeast-1c = "10.42.12.0/24"
#   }
#
#   vpc_id            = aws_vpc.main.id
#   availability_zone = each.key
#   cidr_block        = each.value
# }

resource "aws_egress_only_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    ipv6_cidr_block        = "::/0"
    egress_only_gateway_id = aws_egress_only_internet_gateway.main.id
  }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

resource "aws_security_group" "rails" {
  name   = "practice-terraform-rails"
  vpc_id = aws_vpc.main.id
}

resource "aws_vpc_security_group_egress_rule" "rails" {
  security_group_id = aws_security_group.rails.id
  cidr_ipv6         = "::/0"
  ip_protocol       = "-1"
}

# resource "aws_security_group" "database" {
#   name   = "practice-terraform-database"
#   vpc_id = aws_vpc.main.id
# }

# resource "aws_vpc_security_group_ingress_rule" "postgresql" {
#   security_group_id            = aws_security_group.database.id
#   referenced_security_group_id = aws_security_group.rails.id
#   ip_protocol                  = "tcp"
#   from_port                    = 5432
#   to_port                      = 5432
# }
