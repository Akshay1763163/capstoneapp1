# Negative-test identity: can read the secret object from S3, but has NO KMS permission

data "aws_iam_policy_document" "deny_test_trust" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "AWS"
      identifiers = [data.aws_caller_identity.me.arn]
    }
  }
}

resource "aws_iam_role" "deny_test" {
  name               = "${var.prefix}-deny-test-role"
  assume_role_policy = data.aws_iam_policy_document.deny_test_trust.json
}

data "aws_iam_policy_document" "deny_test" {
  statement {
    sid       = "ReadSecretWithoutKMS"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.evidence.arn}/secrets/app.json"]
  }
}

resource "aws_iam_role_policy" "deny_test" {
  name   = "${var.prefix}-deny-test-policy"
  role   = aws_iam_role.deny_test.name
  policy = data.aws_iam_policy_document.deny_test.json
}

output "deny_test_role_arn" {
  value = aws_iam_role.deny_test.arn
}
