locals {
  # Shared ECS agent user data for Batch EC2 launch templates (MIME multipart).
  batch_ecs_user_data = base64encode(<<-EOF
Content-Type: multipart/mixed; boundary="==MYBOUNDARY=="
MIME-Version: 1.0

--==MYBOUNDARY==
Content-Type: text/x-shellscript; charset="us-ascii"

#!/bin/bash
echo ECS_CLUSTER=${local.compute_env_prefix_name}* >> /etc/ecs/ecs.config
echo ECS_BACKEND_HOST= >> /etc/ecs/ecs.config

--==MYBOUNDARY==--
EOF
  )
}

resource "aws_launch_template" "gpu" {
  count = local.batch_compute_enabled ? 1 : 0

  /* Root volume for the GPU/default Batch compute environment.
     Optional volume_type / iops / throughput keep AMI defaults when null
     (today: gp3 at 3000 IOPS / 125 MB/s). Callers that need faster image
     pulls set those inputs (for example gp3 at 16000 IOPS / 1000 MB/s).
  */
  name = "${var.resource_prefix}batch-launch-tmpl-gpu-100gb${var.resource_suffix}"

  # Defines what IAM Role to assume to grant an Amazon EC2 instance
  # This role must have a policy to access the kms_key_id used to encrypt the EBS volume
  iam_instance_profile {
    arn = aws_iam_instance_profile.ecs_instance_role[0].arn
  }

  # Null image_id allows AWS Batch to decide.
  image_id = var.launch_template_image_id

  user_data = local.batch_ecs_user_data

  block_device_mappings {
    device_name = "/dev/xvda"

    ebs {
      volume_size           = 100
      delete_on_termination = true
      encrypted             = true
      volume_type           = var.compute_environment_ebs_volume_type
      iops                  = var.compute_environment_ebs_iops
      throughput            = var.compute_environment_ebs_throughput
    }
  }

  metadata_options {
    http_endpoint               = var.launch_template_http_endpoint
    http_tokens                 = var.launch_template_http_tokens
    http_put_response_hop_limit = var.launch_template_http_put_response_hop_limit
  }

  tags = var.standard_tags

  lifecycle {
    precondition {
      condition = (
        var.compute_environment_ebs_iops == null
        ? true
        : (
          var.compute_environment_ebs_volume_type == null
          ? false
          : contains(["gp3", "io1", "io2"], var.compute_environment_ebs_volume_type)
        )
      )
      error_message = "compute_environment_ebs_iops requires compute_environment_ebs_volume_type to be set to \"gp3\", \"io1\", or \"io2\"."
    }

    precondition {
      condition = (
        var.compute_environment_ebs_throughput == null
        ? true
        : var.compute_environment_ebs_volume_type == "gp3"
      )
      error_message = "compute_environment_ebs_throughput requires compute_environment_ebs_volume_type to be set to \"gp3\"."
    }

    precondition {
      condition = (
        var.compute_environment_ebs_iops == null || var.compute_environment_ebs_volume_type != "gp3"
        ? true
        : var.compute_environment_ebs_iops >= 3000 && var.compute_environment_ebs_iops <= 16000
      )
      error_message = "compute_environment_ebs_iops must be between 3000 and 16000 when compute_environment_ebs_volume_type is \"gp3\"."
    }

    precondition {
      condition = (
        var.compute_environment_ebs_throughput == null || var.compute_environment_ebs_volume_type != "gp3"
        ? true
        : var.compute_environment_ebs_throughput >= 125 && var.compute_environment_ebs_throughput <= 1000
      )
      error_message = "compute_environment_ebs_throughput must be between 125 and 1000 MiB/s when compute_environment_ebs_volume_type is \"gp3\"."
    }
  }
}

resource "aws_launch_template" "cpu" {
  count = local.batch_compute_enabled ? 1 : 0

  /* To provide a large disk space than the default 8GB for AWS Batch.
     AWS Batch points to this using the latest version, so we can update the disk size here
     and AWS Batch will use that.

     Used by the CPU-only Batch compute environment. Volume type / IOPS /
     throughput are unset so the AMI defaults apply (gp3 3000/125).
  */
  name = "${var.resource_prefix}batch-launch-tmpl-cpu-100gb${var.resource_suffix}"

  # Defines what IAM Role to assume to grant an Amazon EC2 instance
  # This role must have a policy to access the kms_key_id used to encrypt the EBS volume
  iam_instance_profile {
    arn = aws_iam_instance_profile.ecs_instance_role[0].arn
  }

  # Null image_id allows AWS Batch to decide.
  image_id = var.launch_template_image_id

  user_data = local.batch_ecs_user_data

  block_device_mappings {
    device_name = "/dev/xvda"

    ebs {
      volume_size           = 100
      delete_on_termination = true
      encrypted             = true
    }
  }

  metadata_options {
    http_endpoint               = var.launch_template_http_endpoint
    http_tokens                 = var.launch_template_http_tokens
    http_put_response_hop_limit = var.launch_template_http_put_response_hop_limit
  }

  tags = var.standard_tags
}

/*
 Instance profile is a container for an IAM role. On console when we define role
 instance profile is generated but here we have to manually generate. The instance
 profile passes role info to the instance when it starts.
 Ref:
 https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/iam-roles-for-amazon-ec2.html
*/
resource "aws_iam_instance_profile" "ecs_instance_role" {
  count = local.batch_compute_enabled ? 1 : 0
  name  = local.ecs_instance_role_name
  role  = aws_iam_role.ecs_instance_role[0].name
}

resource "aws_security_group" "this" {
  count  = local.batch_compute_enabled ? 1 : 0
  name   = local.batch_security_group_name
  vpc_id = var.metaflow_vpc_id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = var.compute_environment_egress_cidr_blocks
  }

  ingress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    self        = true
    description = "internal traffic"
  }
}

moved {
  from = aws_iam_instance_profile.ecs_instance_role
  to   = aws_iam_instance_profile.ecs_instance_role[0]
}

moved {
  from = aws_security_group.this
  to   = aws_security_group.this[0]
}
