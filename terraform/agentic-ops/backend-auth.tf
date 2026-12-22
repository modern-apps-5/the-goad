# How AgentMinder's gateway logs in to each MCP server.
#
# The agent's own token is for the gateway, and stops there. The gateway
# calls the server with a second token, whose audience is the server's own
# URL and whose scopes are the server's tools. The MCP specification asks
# for this: a server accepts only tokens issued for it. See decision 61.
#
# AgentMinder calls it the Credential mode of an AI Resource Server. Each
# server has five objects for it:
#
#   app         goad-<name>-mcp-backend. The server's URL is its primary
#               audience. AgentMinder finds the app for a token request by
#               primary audience only, and the resource server's own is its
#               gateway route, so it cannot be the same app. It is also the
#               client that asks for the token.
#   policy      lets that client, and no other, have the tool scopes. Never
#               grant a tool scope to an agent: agents get intents.
#   secret      the client's secret, where the token provider reads it.
#   provider    how to ask for the token.
#   credential  tells the gateway to use that provider for this server.

locals {
  backend_names = { for k, s in local.mcp_servers : k => "${s.name}-backend" }
}

resource "restapi_object" "backend_app" {
  for_each = local.mcp_servers

  path         = "/admin/v1/Apps"
  id_attribute = "appId"
  destroy_path = "/admin/v1/Apps/{id}?force=true"
  data = jsonencode({
    status                         = "active"
    name                           = local.backend_names[each.key]
    description                    = "Gateway login to the MCP server ${each.value.name}"
    clientType                     = "CONFIDENTIAL"
    requireAccessControl           = "tenant"
    allowedOpenIDScopes            = ["openid"]
    redirectURIs                   = local.redirect_uris
    allowedGrantTypes              = ["client_credentials"]
    allowedOperations              = ["introspect"]
    userInfoEndpointResponseFormat = "PLAIN_JSON"
    isOidcApp                      = true
    isResourceServerApp            = true
    primaryAudience                = local.mcp_server_apps[each.key].backend
    resScope                       = "urn:rs:${local.backend_names[each.key]}"
    resourceServerScopes = [
      for tool in each.value.tools :
      { scope = tool, description = tool, label = tool, consentRequired = false, isDefaultScope = false, risk = "normal" }
    ]
    metadata = [{ name = "urn:iam:app:oauthAccessTokenExpirySecs", value = "300" }]
  })

  ignore_server_additions = true
}

resource "restapi_object" "backend_role" {
  for_each = local.mcp_servers

  path         = "/admin/v1/AuthZPolicies"
  id_attribute = "policyId"
  data = jsonencode({
    policyName  = local.backend_names[each.key]
    displayName = local.backend_names[each.key]
    # AgentMinder refuses an apostrophe in a policy (error 8800310).
    description   = "Tool scopes for the gateway login to ${each.value.name}"
    policySubType = "role"
    status        = "active"
    matchAnyApp   = false
    apps = [{
      id   = restapi_object.backend_app[each.key].id
      name = local.backend_names[each.key]
    }]
    rules = [{
      conditions = { principal = { clientApp = { operator = "in", value = [restapi_object.backend_app[each.key].id] } } }
      result = {
        effect     = "grant"
        msg        = local.backend_names[each.key]
        privileges = each.value.tools
      }
    }]
  })

  ignore_server_additions = true
}

resource "restapi_object" "backend_secret" {
  for_each = local.mcp_servers

  path         = "/admin/v1/Secrets"
  id_attribute = "secretId"
  data = jsonencode({
    alias       = local.backend_names[each.key]
    description = "Client secret of ${local.backend_names[each.key]}"
    type        = "secret"
    b64Data     = base64encode(restapi_object.backend_app[each.key].api_data["secret"])
  })

  ignore_server_additions = true
  # AgentMinder returns this masked.
  ignore_changes_to = ["b64Data"]
}

resource "restapi_object" "backend_token_provider" {
  for_each = local.mcp_servers

  path         = "/admin/v1/OauthTokenProviders"
  id_attribute = "providerId"
  data = jsonencode({
    providerName                  = local.backend_names[each.key]
    providerType                  = "CustomToken"
    version                       = "1.0"
    securityMethod                = "oauth"
    clientId                      = restapi_object.backend_app[each.key].api_data["clientId"]
    clientSecretAlias             = local.backend_names[each.key]
    oauthTokenUrl                 = "${local.tenant_url}/oauth2/v1/token"
    oauthScopes                   = join(" ", each.value.tools)
    oauthResourceInAzRequest      = "all"
    oauthResourceInAzRequestCsv   = local.mcp_server_apps[each.key].backend
    supportedGrantTypes           = ["client_credentials"]
    oauthTokenIgnoreSslValidation = var.insecure_skip_tls_verify
  })

  ignore_server_additions = true
  # AgentMinder needs it and does not return it.
  ignore_changes_to = ["version"]

  depends_on = [restapi_object.backend_secret, restapi_object.backend_role]
}

resource "restapi_object" "backend_credential" {
  for_each = local.mcp_servers

  path         = "/admin/v1/AICredentials"
  id_attribute = "aiCredentialId"
  data = jsonencode({
    name           = local.backend_names[each.key]
    aiProviderId   = restapi_object.mcp_server[each.key].id
    aiProviderType = "MCP_SERVER"
    credentialType = "oauth2Client"
    default        = true
    priority       = 1
    metadata       = { oauthTokenProviderId = restapi_object.backend_token_provider[each.key].id }
  })

  ignore_server_additions = true
}
