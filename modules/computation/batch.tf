resource "aws_batch_compute_environment" "this" {
  count = local.batch_compute_enabled ? 1 : 0

  /* Unique name for compute environment.
     We use compute_environment_name_prefix opposed to just compute_environment_name as batch compute environments must
     be created and destroyed, never edited. This way when we go to make a "modification" we will stand up a new
     batch compute environment with a new unique name and once that succeeds, the old one will be torn down. If we had
     just used compute_environment_name, then there would be a conflict when we went to stand up the new
     compute_environment that had the modifications applied and the process would fail.
  */
  compute_environment_name_prefix = local.compute_env_prefix_name

  # Give permissions so the batch service can make API calls.
  service_role = aws_iam_role.batch_execution_role[0].arn
  type         = "MANAGED"

  # On destroy, this avoids removing these policies below until compute environments are destroyed
  depends_on = [
    aws_iam_role_policy.grant_iam_pass_role,
    aws_iam_role_policy.grant_custom_access_policy,
    aws_iam_role_policy.grant_iam_custom_policies,
    aws_iam_role_policy.grant_ec2_custom_policies,
  ]

  compute_resources {
    # Give permissions so the ECS container instances can make API call.
    instance_role = aws_iam_instance_profile.ecs_instance_role[0].arn

    # List of types that can be launched.
    instance_type = !local.enable_fargate_on_batch ? var.compute_environment_instance_types : null

    # Range of number of CPUs.
    max_vcpus     = var.compute_environment_max_vcpus
    min_vcpus     = !local.enable_fargate_on_batch ? var.compute_environment_min_vcpus : null
    desired_vcpus = !local.enable_fargate_on_batch ? var.compute_environment_desired_vcpus : null

    # Prefers cheap vCPU approaches
    allocation_strategy = !local.enable_fargate_on_batch ? var.compute_environment_allocation_strategy : null

    # Explicit ECS AMI family so CE replacement keeps AL2023+NVIDIA instead of falling back to Batch defaults.
    dynamic "ec2_configuration" {
      for_each = local.enable_fargate_on_batch ? [] : [var.compute_environment_ec2_image_type]
      content {
        image_type = ec2_configuration.value
        # Empty string means "no override" so callers can pass an unset tfvars value.
        image_id_override = var.compute_environment_image_id_override == "" ? null : var.compute_environment_image_id_override
      }
    }

    /* Links to the GPU launch template (100GB root; optional gp3 IOPS/throughput).
       Uses latest_version so EBS setting updates create a new LT version without
       replacing this compute environment when only the version changes.
    */
    dynamic "launch_template" {
      for_each = aws_launch_template.gpu
      content {
        launch_template_id = launch_template.value.id
        version            = launch_template.value.latest_version
      }
    }

    # Security group to apply to the instances launched.
    security_group_ids = concat([
      aws_security_group.this[0].id,
    ], var.compute_environment_additional_security_group_ids)

    # Which subnets to launch the instances into. Extra subnets apply to this GPU/default environment only.
    subnets = concat([
      var.subnet1_id,
      var.subnet2_id
    ], var.compute_environment_additional_subnet_ids)

    # Type of instance Amazon EC2 for on-demand. Can use "SPOT" to use unused instances at discount if available
    type = local.enable_fargate_on_batch ? "FARGATE" : "EC2"

    tags = !local.enable_fargate_on_batch ? var.standard_tags : null
  }

  lifecycle {
    /* From here https://github.com/terraform-providers/terraform-provider-aws/issues/11077#issuecomment-560416740
       helps with "modifying" batch compute environments which requires creating new ones and deleting old ones
       as no inplace modification can be made
    */
    create_before_destroy = true
    # The batch scaling Lambda owns these. Apply must not reset the daytime floor.
    ignore_changes = [
      compute_resources.0.desired_vcpus,
      compute_resources.0.min_vcpus,
    ]
  }
}

resource "aws_batch_job_queue" "this" {
  count    = local.batch_compute_enabled ? 1 : 0
  name     = local.batch_queue_name
  state    = "ENABLED"
  priority = 1
  compute_environments = [
    aws_batch_compute_environment.this[0].arn
  ]

  tags = var.standard_tags
}

# ============================================================================
# CPU-Only Compute Environment and Job Queue
# ============================================================================

resource "aws_batch_compute_environment" "cpu" {
  count = local.batch_compute_enabled && var.enable_cpu_compute_environment ? 1 : 0

  compute_environment_name_prefix = local.cpu_compute_env_prefix_name

  # Give permissions so the batch service can make API calls.
  service_role = aws_iam_role.batch_execution_role[0].arn
  type         = "MANAGED"

  depends_on = [
    aws_iam_role_policy.grant_iam_pass_role,
    aws_iam_role_policy.grant_custom_access_policy,
    aws_iam_role_policy.grant_iam_custom_policies,
    aws_iam_role_policy.grant_ec2_custom_policies,
  ]

  compute_resources {
    instance_role = aws_iam_instance_profile.ecs_instance_role[0].arn

    # CPU-only instance types
    instance_type = var.cpu_compute_environment_instance_types

    max_vcpus     = var.cpu_compute_environment_max_vcpus
    min_vcpus     = var.cpu_compute_environment_min_vcpus
    desired_vcpus = var.cpu_compute_environment_desired_vcpus

    allocation_strategy = var.cpu_compute_environment_allocation_strategy

    # Explicit ECS AMI family so CE replacement keeps AL2023 instead of falling back to Batch defaults.
    ec2_configuration {
      image_type = var.cpu_compute_environment_ec2_image_type
    }

    # CPU-only launch template (AMI-default gp3; not the GPU EBS IOPS/throughput settings)
    dynamic "launch_template" {
      for_each = aws_launch_template.cpu
      content {
        launch_template_id = launch_template.value.id
        version            = launch_template.value.latest_version
      }
    }

    security_group_ids = concat([
      aws_security_group.this[0].id,
    ], var.compute_environment_additional_security_group_ids)

    subnets = [
      var.subnet1_id,
      var.subnet2_id
    ]

    type = "EC2"

    tags = var.standard_tags
  }

  lifecycle {
    create_before_destroy = true
    # The batch scaling Lambda owns these. Apply must not reset the daytime floor.
    ignore_changes = [
      compute_resources.0.desired_vcpus,
      compute_resources.0.min_vcpus,
    ]
  }
}

resource "aws_batch_job_queue" "cpu" {
  count    = local.batch_compute_enabled && var.enable_cpu_compute_environment ? 1 : 0
  name     = local.cpu_batch_queue_name
  state    = "ENABLED"
  priority = 1
  compute_environments = [
    aws_batch_compute_environment.cpu[0].arn
  ]

  tags = var.standard_tags
}

# Staged rollout: create these queues first (dev ML-infra). Point Tessera SFNs
# at them in a later deploy. Roll back by pointing SFNs at FIFO; do not delete FIFO.
resource "aws_batch_scheduling_policy" "tessera" {
  count = local.batch_compute_enabled && local.enable_fairshare_job_queues ? 1 : 0
  name  = local.fairshare_policy_name

  fair_share_policy {
    compute_reservation = 0
    share_decay_seconds = 3600

    share_distribution {
      share_identifier = "tesseraProduction"
      weight_factor    = 0.25
    }

    share_distribution {
      share_identifier = "tesseraStaging"
      weight_factor    = 1
    }

    share_distribution {
      share_identifier = "tesseraDevelopment"
      weight_factor    = 1
    }

    share_distribution {
      share_identifier = "tesseraEval"
      weight_factor    = 1
    }
  }

  tags = var.standard_tags
}

resource "aws_batch_job_queue" "fairshare" {
  count                 = local.batch_compute_enabled && local.enable_fairshare_job_queues ? 1 : 0
  name                  = local.fairshare_batch_queue_name
  state                 = "ENABLED"
  priority              = 2
  scheduling_policy_arn = aws_batch_scheduling_policy.tessera[0].arn
  compute_environments = [
    aws_batch_compute_environment.this[0].arn
  ]

  tags = var.standard_tags
}

resource "aws_batch_job_queue" "cpu_fairshare" {
  count                 = local.batch_compute_enabled && local.enable_fairshare_job_queues && var.enable_cpu_compute_environment ? 1 : 0
  name                  = local.cpu_fairshare_batch_queue_name
  state                 = "ENABLED"
  priority              = 2
  scheduling_policy_arn = aws_batch_scheduling_policy.tessera[0].arn
  compute_environments = [
    aws_batch_compute_environment.cpu[0].arn
  ]

  tags = var.standard_tags
}

moved {
  from = aws_batch_compute_environment.this
  to   = aws_batch_compute_environment.this[0]
}

moved {
  from = aws_batch_job_queue.this
  to   = aws_batch_job_queue.this[0]
}
