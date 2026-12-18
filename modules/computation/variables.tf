variable "batch_type" {
  type        = string
  description = "AWS Batch Compute Type ('ec2', 'fargate')"
  default     = "ec2"
}

variable "enable_batch_compute" {
  type        = bool
  default     = true
  description = "Create Batch compute environments and queues. Only the development stack should set this."
}

variable "compute_environment_desired_vcpus" {
  type        = number
  description = "Desired Starting VCPUs for Batch Compute Environment [0-16] for EC2 Batch Compute Environment (ignored for Fargate)"
}

variable "compute_environment_instance_types" {
  type        = list(string)
  description = "The instance types for the compute environment as a comma-separated list"
}

variable "compute_environment_max_vcpus" {
  type        = number
  description = "Maximum VCPUs for Batch Compute Environment [16-96]"
}

variable "compute_environment_min_vcpus" {
  type        = number
  description = "Minimum VCPUs for Batch Compute Environment [0-16] for EC2 Batch Compute Environment (ignored for Fargate)"
}

variable "compute_environment_egress_cidr_blocks" {
  type        = list(string)
  default     = ["0.0.0.0/0"]
  description = "CIDR blocks to which egress is allowed from the Batch Compute environment's security group"
}

variable "compute_environment_additional_security_group_ids" {
  type        = list(string)
  default     = []
  description = "Additional security group ids to apply to the Batch Compute environment"
}

variable "compute_environment_allocation_strategy" {
  type        = string
  default     = "BEST_FIT"
  description = "Allocation strategy for Batch Compute environment (BEST_FIT, BEST_FIT_PROGRESSIVE, SPOT_CAPACITY_OPTIMIZED)"
}

variable "iam_partition" {
  type        = string
  default     = "aws"
  description = "IAM Partition (Select aws-us-gov for AWS GovCloud, otherwise leave as is)"
}

variable "resource_prefix" {
  type        = string
  description = "Prefix given to all AWS resources to differentiate between applications"
}

variable "resource_suffix" {
  type        = string
  description = "Suffix given to all AWS resources to differentiate between environment and workspace"
}

variable "metaflow_vpc_id" {
  type        = string
  description = "ID of the Metaflow VPC this SageMaker notebook instance is to be deployed in"
}

variable "standard_tags" {
  type        = map(string)
  description = "The standard tags to apply to every AWS resource."
}

variable "subnet1_id" {
  type        = string
  description = "The first private subnet used for redundancy"
}

variable "subnet2_id" {
  type        = string
  description = "The second private subnet used for redundancy"
}

variable "compute_environment_additional_subnet_ids" {
  type        = list(string)
  description = "Extra subnet IDs for the GPU/default Batch compute environment only. Changing this replaces that compute environment."
  default     = []
  nullable    = false
}

variable "launch_template_http_endpoint" {
  type        = string
  description = "Whether the metadata service is available. Can be 'enabled' or 'disabled'"
  default     = "enabled"
}

variable "launch_template_http_tokens" {
  type        = string
  description = "Whether or not the metadata service requires session tokens, also referred to as Instance Metadata Service Version 2 (IMDSv2). Can be 'optional' or 'required'"
  default     = "optional"
}

variable "launch_template_http_put_response_hop_limit" {
  type        = number
  description = "The desired HTTP PUT response hop limit for instance metadata requests. Can be an integer from 1 to 64"
  default     = 2
}

variable "launch_template_image_id" {
  type        = string
  description = "AMI id for launch template, defaults to allow AWS Batch to decide"
  nullable    = true
  default     = null
}

variable "compute_environment_ebs_volume_type" {
  type        = string
  description = "EBS volume type for the GPU/default Batch launch template root volume. Null keeps the AMI default (gp3)."
  nullable    = true
  default     = null
}

variable "compute_environment_ebs_iops" {
  type        = number
  description = "Provisioned IOPS for the GPU/default Batch launch template root volume. Null keeps the AMI default (3000 for gp3)."
  nullable    = true
  default     = null
}

variable "compute_environment_ebs_throughput" {
  type        = number
  description = "Provisioned throughput in MiB/s for the GPU/default Batch launch template root volume. Null keeps the AMI default (125 for gp3)."
  nullable    = true
  default     = null
}

variable "compute_environment_ec2_image_type" {
  type        = string
  description = "AWS Batch ec2_configuration image_type for the GPU/default compute environment (e.g. ECS_AL2023_NVIDIA)."
  nullable    = false
  default     = "ECS_AL2023_NVIDIA"
}

variable "compute_environment_image_id_override" {
  type        = string
  description = "AMI id for the GPU/default Batch compute environment (ec2_configuration image_id_override), e.g. a pre-baked ECS GPU AMI with the Metaflow images. Null or empty keeps the AMI AWS Batch selects for image_type. Ignored by AWS if the launch template sets image_id. Changing it replaces the compute environment."
  nullable    = true
  default     = null

  validation {
    condition     = var.compute_environment_image_id_override == null || var.compute_environment_image_id_override == "" || can(regex("^ami-[0-9a-f]{8,17}$", var.compute_environment_image_id_override))
    error_message = "compute_environment_image_id_override must be null, empty, or an AMI id like ami-0123456789abcdef0."
  }
}

# ============================================================================
# CPU Compute Environment Variables
# ============================================================================

variable "enable_cpu_compute_environment" {
  type        = bool
  description = "Whether to create a separate CPU-only compute environment and job queue"
  default     = false
}

variable "cpu_compute_environment_instance_types" {
  type        = list(string)
  description = "The instance types for the CPU compute environment"
  default     = ["m5.large", "m5.xlarge", "m5.2xlarge", "c5.large", "c5.xlarge", "c5.2xlarge"]
}

variable "cpu_compute_environment_min_vcpus" {
  type        = number
  description = "Minimum VCPUs for CPU Batch Compute Environment"
  default     = 0
}

variable "cpu_compute_environment_desired_vcpus" {
  type        = number
  description = "Desired Starting VCPUs for CPU Batch Compute Environment"
  default     = 0
}

variable "cpu_compute_environment_max_vcpus" {
  type        = number
  description = "Maximum VCPUs for CPU Batch Compute Environment"
  default     = 32
}

variable "cpu_compute_environment_allocation_strategy" {
  type        = string
  default     = "BEST_FIT_PROGRESSIVE"
  description = "Allocation strategy for CPU Batch Compute environment (BEST_FIT, BEST_FIT_PROGRESSIVE, SPOT_CAPACITY_OPTIMIZED)"
}

variable "cpu_compute_environment_ec2_image_type" {
  type        = string
  description = "AWS Batch ec2_configuration image_type for the CPU-only compute environment (e.g. ECS_AL2023)."
  nullable    = false
  default     = "ECS_AL2023"
}
