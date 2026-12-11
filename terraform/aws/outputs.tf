output "app_url" {
  description = "Public URL of the Beanstalk environment."
  value       = "http://${aws_elastic_beanstalk_environment.env.cname}"
}

output "application_name" {
  value = aws_elastic_beanstalk_application.app.name
}

output "environment_name" {
  value = aws_elastic_beanstalk_environment.env.name
}

output "platform" {
  description = "Beanstalk platform picked by the solution-stack lookup."
  value       = data.aws_elastic_beanstalk_solution_stack.node22.name
}

output "artifacts_bucket" {
  value = aws_s3_bucket.artifacts.id
}
