output "asg_name" {
  value = aws_autoscaling_group.this.name
}

output "alb_dns_name" {
  value = aws_lb.this.dns_name
}

output "instance_security_group_id" {
  value = aws_security_group.instance.id
}

output "scale_out_policy_arn" {
  value = aws_autoscaling_policy.scale_out.arn
}

output "scale_in_policy_arn" {
  value = aws_autoscaling_policy.scale_in.arn
}
