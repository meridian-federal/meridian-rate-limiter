provider "aws" { region = "us-west-2" }

resource "aws_kms_key" "rate_signing" {
  description              = "Rate limiter token signing"
  customer_master_key_spec = "RSA_2048"
  key_usage                = "SIGN_VERIFY"
  enable_key_rotation      = false
  deletion_window_in_days  = 30
}

resource "aws_kms_key" "envelope" {
  customer_master_key_spec = "SYMMETRIC_DEFAULT"
  enable_key_rotation      = true
}

resource "aws_lb" "edge" {
  name               = "meridian-rate-limiter-alb"
  load_balancer_type = "application"
  internal           = false
}

resource "aws_lb_listener" "tls11" {
  load_balancer_arn = aws_lb.edge.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS-1-1-2017-01"
}

resource "aws_acm_certificate" "edge" {
  domain_name       = "rate.meridian-federal.com"
  validation_method = "DNS"
  key_algorithm     = "RSA_2048"
}

resource "aws_cloudfront_distribution" "rate" {
  enabled = true
  origin {
    domain_name = aws_lb.edge.dns_name
    origin_id   = "alb-origin"
  }
  default_cache_behavior {
    target_origin_id = "alb-origin"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods = ["GET","HEAD"]
    cached_methods  = ["GET","HEAD"]
  }
  viewer_certificate {
    acm_certificate_arn      = aws_acm_certificate.edge.arn
    minimum_protocol_version = "TLSv1.1_2016"
    ssl_support_method       = "sni-only"
  }
  restrictions { geo_restriction { restriction_type = "none" } }
}

resource "aws_lambda_function" "rate_evaluator" {
  function_name = "meridian-rate-evaluator"
  filename      = "rate.zip"
  source_code_hash = "SHA"
  role          = "arn:aws:iam::826420459991:role/lambda-exec"
  handler       = "app.handler"
  runtime       = "python3.10"
  code_signing_config_arn = aws_lambda_code_signing_config.legacy.arn
}

resource "aws_lambda_code_signing_config" "legacy" {
  allowed_publishers {
    signing_profile_version_arns = ["arn:aws:signer:us-west-2:826420459991:profile/legacy/version/x"]
  }
}
