# Configure the Terraform providers for both AWS and Cloudflare
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 4.0"
    }
  }
}

# Configure the AWS provider
provider "aws" {
  region = "ap-southeast-3"
}

# Configure the Cloudflare provider (it will use the environment variable for the API token)
provider "cloudflare" {}

# --- AWS S3 RESOURCES ---

# 1. Create an S3 bucket with a unique name
resource "aws_s3_bucket" "website_bucket" {
  # FIX: The bucket name MUST match the domain name exactly.
  bucket = "tf-portfolio.cyramedia.com"
}

# 2. Add this resource to disable the "Block Public Access" setting
resource "aws_s3_bucket_public_access_block" "public_access" {
  bucket = aws_s3_bucket.website_bucket.id

  block_public_acls       = false
  block_public_policy     = false
  ignore_public_acls      = false
  restrict_public_buckets = false
}

# 3. Configure the bucket for static website hosting
resource "aws_s3_bucket_website_configuration" "website_config" {
  bucket = aws_s3_bucket.website_bucket.id

  index_document {
    suffix = "index.html"
  }
}

# 4. Create a public-read bucket policy
# This depends on the public access block being disabled first
resource "aws_s3_bucket_policy" "bucket_policy" {
  bucket = aws_s3_bucket.website_bucket.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Principal = "*"
        Action    = "s3:GetObject"
        Resource  = "${aws_s3_bucket.website_bucket.arn}/*"
      },
    ]
  })

  # Add an explicit dependency on the public_access_block resource
  depends_on = [aws_s3_bucket_public_access_block.public_access]
}

# 5. Upload a simple index.html file
resource "aws_s3_object" "index_file" {
  bucket       = aws_s3_bucket.website_bucket.id
  key          = "index.html"
  source       = "index.html"
  content_type = "text/html"
  etag         = filemd5("index.html")
}

# --- CLOUDFLARE DNS RESOURCE ---

# 6. Create a CNAME record in Cloudflare to point to the S3 website
resource "cloudflare_record" "portfolio_cname" {
  zone_id = "206f5b7bc239115dd3c09ab860b22a54"
  name    = "tf-portfolio" # This is the subdomain part
  
  # FIX: Changed 'value' to 'content' to resolve the deprecation warning.
  content = aws_s3_bucket_website_configuration.website_config.website_endpoint
  
  type    = "CNAME"
  ttl     = 1 # Use 1 for auto TTL
  proxied = true
}


# --- OUTPUTS ---

# Output the S3 website URL
output "s3_website_url" {
  description = "The direct S3 website endpoint URL."
  value       = aws_s3_bucket_website_configuration.website_config.website_endpoint
}

# Output the final Cloudflare subdomain URL
output "cloudflare_url" {
  description = "The final portfolio URL managed by Cloudflare."
  value       = "https://${cloudflare_record.portfolio_cname.hostname}"
}
