aws_account_id = "975050264917"
name           = "webapp"
container_port = 8000
app_image_tag  = "sha-61686899ad0eb194d02ac667c36e0a8011aade48-46252997842-1"
desired_count  = 1

# OIDC
oidc = {
  issuer_url      = "https://cognito-idp.us-east-1.amazonaws.com/us-east-1_2iqW0k2mK"
  client_id       = "6bvnf05snck9gda2tbluvhnnid"
  secret_arn      = "arn:aws:secretsmanager:us-east-1:975050264917:secret:webapp/oidc-pdcFkc"
  proxy_image_tag = "proxy-v7.15.6"
}