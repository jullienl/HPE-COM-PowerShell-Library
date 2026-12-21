#------------------- FUNCTIONS FOR HPE GreenLake WEBHOOKS -----------------------------------------------------------------------------------------------------------------------------------------------

using module .\Constants.psm1

# Friendly names accepted by -EventType in the webhook subscription cmdlets, mapped to their HPE GreenLake event type.
$script:GLWebhookEventTypes = [ordered]@{
    'Audit log created'      = 'com.hpe.greenlake.audit-log.v1.logs.created'
    'Expiring subscriptions' = 'com.hpe.greenlake.subscriptions.v1.expiring-subscriptions'
}

# Public Functions
Function Get-HPEGLWebhook {
    <#
    .SYNOPSIS
    Retrieve webhook resources in a workspace.

    .DESCRIPTION
    This Cmdlet retrieves a collection of webhooks available in the workspace.
    Use the -Show* parameters to filter results by webhook status.

    .PARAMETER Name 
    An optional parameter to specify the name of a webhook to display.

    .PARAMETER ShowActive
    Returns only webhooks with a status of ACTIVE.

    .PARAMETER ShowDisabled
    Returns only webhooks with a status of DISABLED.

    .PARAMETER ShowPending
    Returns only webhooks with a status of PENDING.

    .PARAMETER ShowWarning
    Returns only webhooks with a status of WARNING.

    .PARAMETER ShowError
    Returns only webhooks with a status of ERROR.

    .PARAMETER ShowRecentDeliveries
    When specified along with -Name, returns the recent delivery history for the named webhook.
    Each delivery record shows the outcome status, HTTP response code, and timestamp of a recent event delivery attempt.

    .PARAMETER WhatIf 
    Shows the raw REST API call that would be made to HPE GreenLake instead of sending the request. This option is useful for understanding the inner workings of the native REST API calls used by the cmdlet.

    .EXAMPLE
    Get-HPEGLWebhook 

    Returns all webhooks available in the workspace.

    .EXAMPLE
    Get-HPEGLWebhook -Name 'Webhook for audit log events'

    Returns the webhook resource named 'Webhook for audit log events'.

    .EXAMPLE
    Get-HPEGLWebhook -ShowActive

    Returns all webhooks with a status of ACTIVE.

    .EXAMPLE
    Get-HPEGLWebhook -ShowWarning -ShowError

    Returns all webhooks with a status of WARNING or ERROR.

    .EXAMPLE
    Get-HPEGLWebhook -Name 'Webhook for audit log events' -ShowRecentDeliveries

    Returns the recent delivery history for the webhook named 'Webhook for audit log events'.

    .INPUTS
    None. You cannot pipe objects to this Cmdlet.

   #>
    [CmdletBinding(DefaultParameterSetName = 'Default')]
    Param( 

        [Parameter(ParameterSetName = 'Default')]
        [Parameter(Mandatory, ParameterSetName = 'RecentDeliveries')]
        [ValidateNotNullOrEmpty()]
        [String]$Name,

        [Parameter(ParameterSetName = 'Default')]
        [Switch]$ShowActive,

        [Parameter(ParameterSetName = 'Default')]
        [Switch]$ShowDisabled,

        [Parameter(ParameterSetName = 'Default')]
        [Switch]$ShowPending,

        [Parameter(ParameterSetName = 'Default')]
        [Switch]$ShowWarning,

        [Parameter(ParameterSetName = 'Default')]
        [Switch]$ShowError,

        [Parameter(Mandatory, ParameterSetName = 'RecentDeliveries')]
        [Switch]$ShowRecentDeliveries,

        [Switch]$WhatIf
       
    ) 

    Begin {

        $Caller = (Get-PSCallStack)[1].Command

        "[{0}] Called from: {1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), $Caller | Write-Verbose
    
    }

    Process {
        
        "[{0}] Bound PS Parameters: {1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), ($PSBoundParameters | out-string) | Write-Verbose

        if ($PSCmdlet.ParameterSetName -eq 'RecentDeliveries') {

            try {
                $WebhookResource = Get-HPEGLWebhook -Name $Name
                $WebhookID = $WebhookResource.id
            }
            catch {
                $PSCmdlet.ThrowTerminatingError($_)
            }

            if (-not $WebhookID) {
                "[{0}] Webhook '{1}' cannot be found in the workspace." -f $MyInvocation.InvocationName.ToString().ToUpper(), $Name | Write-Verbose
                return
            }

            "[{0}] Webhook '{1}' found with ID: '{2}'. Fetching recent deliveries." -f $MyInvocation.InvocationName.ToString().ToUpper(), $Name, $WebhookID | Write-Verbose

            $Uri = (Get-GLWebhooksUri) + "/" + $WebhookID + "/recent-deliveries"

            try {
                [Array]$CollectionList = Invoke-HPEGLWebRequest -Method Get -Uri $Uri -WhatIfBoolean $WhatIf -Verbose:$VerbosePreference -ErrorAction Stop
            }
            catch {
                $PSCmdlet.ThrowTerminatingError($_)
            }

            if ($Null -ne $CollectionList) {
                foreach ($item in $CollectionList) {
                    $item | Add-Member -NotePropertyName 'delivery'     -NotePropertyValue $item.requestBody.type  -Force
                    $item | Add-Member -NotePropertyName 'response'     -NotePropertyValue $item.httpResponseCode  -Force
                    $item | Add-Member -NotePropertyName 'webhookName'  -NotePropertyValue $Name                   -Force
                }
                $ReturnData = Invoke-RepackageObjectWithType -RawObject $CollectionList -ObjectName "GL.WebhookDeliveries"
                $ReturnData = $ReturnData | Sort-Object -Descending createdAt
                return $ReturnData
            }
            else {
                return
            }

        }
        else {

            $Uri = Get-GLWebhooksUri

            try {
                [Array]$CollectionList = Invoke-HPEGLWebRequest -Method Get -Uri $Uri -WhatIfBoolean $WhatIf -Verbose:$VerbosePreference -ErrorAction Stop
    
            }
            catch {
                $PSCmdlet.ThrowTerminatingError($_)
                       
            }           
            
            $ReturnData = @()
           
            if ($Null -ne $CollectionList) {

                if ($Name) {
                    $CollectionList = @($CollectionList | Where-Object { $_.name -ieq $Name })
                }

                # Apply status filter if any -Show* switch is specified
                $StatusFilters = @()
                if ($ShowActive)   { $StatusFilters += 'ACTIVE' }
                if ($ShowDisabled) { $StatusFilters += 'DISABLED' }
                if ($ShowPending)  { $StatusFilters += 'PENDING' }
                if ($ShowWarning)  { $StatusFilters += 'WARNING' }
                if ($ShowError)    { $StatusFilters += 'ERROR' }

                if ($StatusFilters.Count -gt 0) {
                    $CollectionList = @($CollectionList | Where-Object { $_.status -in $StatusFilters })
                }

                $ReturnData = Invoke-RepackageObjectWithType -RawObject $CollectionList -ObjectName "GL.Webhooks"    
                $ReturnData = $ReturnData | Sort-Object name
            
                return $ReturnData 
                    
            }
            else {

                return
                    
            }         
        }
    }
}

Function New-HPEGLWebhook {
    <#
    .SYNOPSIS
    Creates a new webhook in the workspace.

    .DESCRIPTION
    This Cmdlet registers a new webhook with a destination endpoint and authentication settings.
    After creating the webhook, use Add-HPEGLWebhookSubscription to subscribe it to event types.
    The webhook does not receive any event until at least one event subscription is added.

    By default, HPE GreenLake sends an HMAC SHA-256 challenge request to the destination endpoint
    during registration to verify the URL is reachable and correctly configured. Use -SkipVerification
    to bypass this check and create the webhook in ACTIVE status immediately.
    
    An optional secondary shared secret can be specified with -SecondarySecret to enable zero-downtime
    secret rotation. When a secondary secret is provided, HPE GreenLake signs each delivery with BOTH
    secrets simultaneously (dualSecret mode). This allows you to update the primary secret on the
    receiving side without missing any events during the transition.
        
    .PARAMETER Name 
    Specifies the name of the webhook to create.

    .PARAMETER Description
    Specifies an optional short description to identify the purpose of the webhook.

    .PARAMETER Destination 
    Specifies the HTTPS webhook endpoint capable of receiving HTTP GET and POST requests.

    .PARAMETER Secret
    A shared secret used to sign webhook deliveries. HPE GreenLake includes this value 
    in each request so the receiving endpoint can validate the request origin.
    Required for all authentication types, including 'No authentication'.

    .PARAMETER AuthenticationType
    Specifies the authentication type used when HPE GreenLake calls the webhook destination endpoint.
    Valid values are: 'API Key', 'OAuth', 'No authentication'.

    .PARAMETER ApiKey
    The API key value sent by HPE GreenLake in each request to the webhook destination.
    Required when -AuthenticationType is 'API Key'.

    .PARAMETER ClientId
    The OAuth 2.0 client ID used to obtain access tokens for authenticating webhook delivery.
    Required when -AuthenticationType is 'OAuth'.

    .PARAMETER ClientSecret
    The OAuth 2.0 client secret corresponding to the specified client ID.
    Required when -AuthenticationType is 'OAuth'.

    .PARAMETER IssuerUrl
    The base URL of the OAuth 2.0 token issuer (authorization server) used to obtain access tokens.
    Required when -AuthenticationType is 'OAuth'.

    .PARAMETER BatchingEnabled
    When specified, events will be sent in batches of 10 or when the oldest event in a batch is 1 minute old.

    .PARAMETER SkipVerification
    When specified, bypasses the HMAC SHA-256 challenge request handshake that HPE GreenLake normally
    sends to the destination endpoint during webhook registration. The webhook is created in ACTIVE
    status immediately without verifying that the endpoint is reachable.
    By default, the challenge request is enabled, and the webhook remains in PENDING status until 
    the destination endpoint responds correctly to the challenge.

    .PARAMETER SecondarySecret
    An optional secondary shared secret used to enable zero-downtime secret rotation (dual-secret mode).
    When provided, HPE GreenLake signs each event delivery with both the primary and secondary secrets
    simultaneously. This allows you to update the secret on the receiving endpoint without missing
    any events during the transition. Once the rotation is complete, use Set-HPEGLWebhook to remove
    the secondary secret.
    
    .PARAMETER WhatIf
    Shows the raw REST API call that would be made to HPE GreenLake instead of sending the request. This option is useful for understanding the inner workings of the native REST API calls used by the cmdlet.

    .EXAMPLE
    $Secret = ConvertTo-SecureString "my-webhook-secret" -AsPlainText -Force
    New-HPEGLWebhook -Name "Webhook for audit log events" `
    -Destination "https://hook.eu2.make.com/baea2fa0f8be4d546445c98253392058" `
    -Secret $Secret `
    -AuthenticationType "No authentication"

    Creates a webhook with no authentication.
    Use Add-HPEGLWebhookSubscription to subscribe this webhook to event types.

    .EXAMPLE
    $Secret = ConvertTo-SecureString "my-webhook-secret" -AsPlainText -Force
    New-HPEGLWebhook -Name "Webhook for platform events" `
    -Destination "https://hook.eu2.make.com/baea2fa0f8be4d546445c98253392058" `
    -Secret $Secret `
    -AuthenticationType "No authentication"

    Add-HPEGLWebhookSubscription -WebhookName "Webhook for platform events" -EventType 'Audit log created', 'Expiring subscriptions'

    Complete setup: creates the webhook (step 1), then subscribes it to audit log created and expiring subscriptions events (step 2).
    A webhook does not receive any event until at least one event subscription is added.

    .EXAMPLE
    $Secret = ConvertTo-SecureString "my-webhook-secret" -AsPlainText -Force
    $ApiKey = ConvertTo-SecureString "my-secret-api-key" -AsPlainText -Force
    New-HPEGLWebhook -Name "Webhook for audit log events" `
    -Destination "https://hook.eu2.make.com/baea2fa0f8be4d546445c98253392058" `
    -Secret $Secret `
    -AuthenticationType "API Key" -ApiKey $ApiKey

    Creates a webhook that uses API Key authentication.

    .EXAMPLE
    $Secret = ConvertTo-SecureString "my-webhook-secret" -AsPlainText -Force
    $ClientSecret = ConvertTo-SecureString "my-client-secret" -AsPlainText -Force
    New-HPEGLWebhook -Name "Webhook for OAuth events" `
    -Destination "https://hook.eu2.make.com/baea2fa0f8be4d546445c98253392058" `
    -Secret $Secret `
    -AuthenticationType "OAuth" `
    -ClientId "my-client-id" `
    -ClientSecret $ClientSecret `
    -IssuerUrl "https://auth.example.com"

    Creates a webhook that uses OAuth 2.0 authentication.

    .EXAMPLE
    $Secret = ConvertTo-SecureString "my-webhook-secret" -AsPlainText -Force
    New-HPEGLWebhook -Name "Webhook for testing" `
    -Destination "https://hook.eu2.make.com/baea2fa0f8be4d546445c98253392058" `
    -Secret $Secret `
    -AuthenticationType "No authentication" `
    -SkipVerification

    Creates a webhook without performing the challenge request handshake. The webhook is immediately ACTIVE.

    .EXAMPLE
    $Secret = ConvertTo-SecureString "my-webhook-secret" -AsPlainText -Force
    $SecondarySecret = ConvertTo-SecureString "my-secondary-secret" -AsPlainText -Force
    New-HPEGLWebhook -Name "Webhook for audit log events" `
    -Destination "https://hook.eu2.make.com/baea2fa0f8be4d546445c98253392058" `
    -Secret $Secret `
    -SecondarySecret $SecondarySecret `
    -AuthenticationType "No authentication"

    Creates a webhook with dual-secret authentication enabled for zero-downtime secret rotation.

    .INPUTS
    Pipeline input is not supported

    .OUTPUTS
    System.Collections.ArrayList
        A custom status object or array of objects containing the following PsCustomObject keys:  
        * Name - Name of the webhook attempted to be created
        * Status - Status of the creation attempt (Failed for http error return; Complete if creation is successful; Warning if no action is needed) 
        * Details - More information about the status 
        * Exception: Information about any exceptions generated during the operation.

   #>

    [CmdletBinding()]
    Param( 
        
        [Parameter (Mandatory)]
        [ValidateScript({ $_.Length -lt 256 })]
        [String]$Name,

        [ValidateScript({ $_.Length -lt 256 })]
        [String]$Description,
        
        [Parameter (Mandatory)]
        [ValidateScript({
                if ($_ -match '^https?:\/\/[a-zA-Z0-9-\.]+\.[a-z]{2,4}(/\S*)?$') {
                    return $true
                }
                else {
                    throw "The URL '$_' is not a valid HTTP/HTTPS URL."
                }
            })]
        [String]$Destination,

        [Parameter (Mandatory)]
        [ValidateSet('API Key', 'OAuth', 'No authentication')]
        [String]$AuthenticationType,

        [Parameter (Mandatory)]
        [SecureString]$Secret,

        [SecureString]$ApiKey,

        [ValidateNotNullOrEmpty()]
        [String]$ClientId,

        [SecureString]$ClientSecret,

        [ValidateScript({
                if ($_ -match '^https?:\/\/[a-zA-Z0-9-\.]+\.[a-z]{2,4}(/\S*)?$') {
                    return $true
                }
                else {
                    throw "The URL '$_' is not a valid HTTP/HTTPS URL."
                }
            })]
        [String]$IssuerUrl,

        [Switch]$BatchingEnabled,

        [Switch]$SkipVerification,

        [SecureString]$SecondarySecret,
        
        [Switch]$WhatIf
    ) 

    Begin {

        $Caller = (Get-PSCallStack)[1].Command

        "[{0}] Called from: '{1}'" -f $MyInvocation.InvocationName.ToString().ToUpper(), $Caller | Write-Verbose

        $CreateWebhookStatus = [System.Collections.ArrayList]::new()

    }

    Process {

        "[{0}] Bound PS Parameters: `n{1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), ($PSBoundParameters | out-string) | Write-Verbose

        $Uri = Get-GLWebhooksUri

        # Build object for the output
        $objStatus = [pscustomobject]@{
  
            Name      = $Name
            Status    = $Null
            Details   = $Null
            Exception = $Null
        }

        try {
            $WebhookResource = Get-HPEGLWebhook -Name $Name

        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)

        }

        if ($WebhookResource) {
            
            "[{0}] Webhook '{1}' is already present in the workspace!" -f $MyInvocation.InvocationName.ToString().ToUpper(), $Name | Write-Verbose
    
            if ($WhatIf) {
                $ErrorMessage = "Webhook '{0}': Resource is already present in the workspace! No action needed." -f $Name
                Write-Warning "$ErrorMessage Cannot display API request."
                return
            }
            else {
                $objStatus.Status = "Warning"
                $objStatus.Details = "Webhook already exists in the workspace! No action needed."
            }

        }
        else {

            # Validate authentication-type-specific parameters
            if ($AuthenticationType -eq 'API Key' -and -not $ApiKey) {
                $ErrorMessage = "Webhook '{0}': Parameter -ApiKey is required when -AuthenticationType is 'API Key'." -f $Name
                if ($WhatIf) {
                    Write-Warning "$ErrorMessage Cannot display API request."
                    return
                }
                else {
                    $objStatus.Status = "Warning"
                    $objStatus.Details = "Parameter -ApiKey is required when -AuthenticationType is 'API Key'."
                }
            }
            elseif ($AuthenticationType -eq 'OAuth') {
                $missingOAuthParams = @()
                if (-not $ClientId)     { $missingOAuthParams += '-ClientId' }
                if (-not $ClientSecret) { $missingOAuthParams += '-ClientSecret' }
                if (-not $IssuerUrl)    { $missingOAuthParams += '-IssuerUrl' }
                if ($missingOAuthParams.Count -gt 0) {
                    $ErrorMessage = "Webhook '{0}': Parameter(s) {1} required when -AuthenticationType is 'OAuth'." -f $Name, ($missingOAuthParams -join ', ')
                    if ($WhatIf) {
                        Write-Warning "$ErrorMessage Cannot display API request."
                        return
                    }
                    else {
                        $objStatus.Status = "Warning"
                        $objStatus.Details = "Parameter(s) {0} required when -AuthenticationType is 'OAuth'." -f ($missingOAuthParams -join ', ')
                    }
                }
            }

            if (-not $objStatus.Status) {

                # Map authentication type to API value
                $authTypeMap = @{
                    'API Key'           = 'APIKey'
                    'OAuth'             = 'Oauth'
                    'No authentication' = ''
                }

                # Build payload
                $payloadObj = @{
                    name        = $Name
                    destination = $Destination
                    secret      = [System.Net.NetworkCredential]::new('', $Secret).Password
                    authType    = $authTypeMap[$AuthenticationType]
                    batching    = $BatchingEnabled.IsPresent
                }

                if ($Description) {
                    $payloadObj.description = $Description
                }

                if ($SkipVerification) {
                    $payloadObj.challengeRequestEnabled = $false
                }

                if ($SecondarySecret) {
                    $payloadObj.secondarySecret = [System.Net.NetworkCredential]::new('', $SecondarySecret).Password
                }

                if ($AuthenticationType -eq 'API Key') {
                    $payloadObj.apiKey = [System.Net.NetworkCredential]::new('', $ApiKey).Password
                }
                elseif ($AuthenticationType -eq 'OAuth') {
                    $payloadObj.clientId     = $ClientId
                    $payloadObj.clientSecret = [System.Net.NetworkCredential]::new('', $ClientSecret).Password
                    $payloadObj.issuerUrl    = $IssuerUrl
                }

                $payload = ConvertTo-Json $payloadObj
                
                try {
                    $Response = Invoke-HPEGLWebRequest -Uri $Uri -method POST -body $payload -WhatIfBoolean $WhatIf -Verbose:$VerbosePreference    
    
                    if (-not $WhatIf) {
    
                        "[{0}] Webhook creation raw response: `n{1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), $Response | Write-Verbose
                        
                        "[{0}] Webhook '{1}' successfully created in the workspace" -f $MyInvocation.InvocationName.ToString().ToUpper(), $name | Write-Verbose
                            
                        $objStatus.Status = "Complete"
                        $objStatus.Details = "Webhook successfully created."
    
                    }
    
                }
                catch {
    
                    if (-not $WhatIf) {
                        $objStatus.Status = "Failed"
                        $objStatus.Details = if ($_.Exception.Message) { $_.Exception.Message } else { "Webhook cannot be created!"}
                        $objStatus.Exception = $Global:HPECOMInvokeReturnData 
                    }
                }           
            }
        }

                     
        if (-not $WhatIf) { [void] $CreateWebhookStatus.add($objStatus) }

    }

    end {

        if ($CreateWebhookStatus.Count -gt 0) {

            $CreateWebhookStatus = Invoke-RepackageObjectWithType -RawObject $CreateWebhookStatus -ObjectName "GL.objStatus.NSDE"    
            Return $CreateWebhookStatus
        }


    }
}

Function Set-HPEGLWebhook {
    <#
    .SYNOPSIS
    Update an existing webhook in the workspace.

    .DESCRIPTION
    This Cmdlet is used to update an existing webhook. Only the parameters explicitly provided are updated;
    all other webhook settings remain unchanged.
    To manage event subscriptions, use Add-HPEGLWebhookSubscription and Remove-HPEGLWebhookSubscription.

    Shared secret management: use -Secret to rotate the primary secret and -SecondarySecret to add or
    remove the secondary secret used for zero-downtime rotation. When a secondary secret is present,
    HPE GreenLake signs deliveries with both secrets simultaneously (dualSecret mode). To remove the
    secondary secret after rotation is complete, use Set-HPEGLWebhook -SecondarySecret ([securestring]::new()).
    
    Challenge request management: use -SkipVerification to disable the challenge request handshake
    or -EnableChallengeRequest to re-enable it. These two switches are mutually exclusive.
        
    .PARAMETER Name
    Specifies the name of the webhook to update.

    .PARAMETER NewName
    Specifies the new name for the webhook.

    .PARAMETER Destination
    Specifies the new HTTPS webhook endpoint that is able to receive HTTP GET and POST requests.

    .PARAMETER Secret
    The new primary shared secret used to sign webhook deliveries.
    HPE GreenLake includes this value in each request so the receiving endpoint can validate the request origin.

    .PARAMETER SecondarySecret
    An optional secondary shared secret used to enable zero-downtime secret rotation (dual-secret mode).
    When provided, HPE GreenLake signs each event delivery with both the primary and secondary secrets
    simultaneously. Once the rotation is complete on the receiving side, remove the secondary secret
    by calling Set-HPEGLWebhook with -SecondarySecret ([securestring]::new()) (an empty secret).
    Note: ConvertTo-SecureString "" cannot be used to create an empty secret, as it rejects empty strings.

    .PARAMETER SkipVerification
    When specified, disables the challenge request handshake (sets challengeRequestEnabled to false).
    Cannot be combined with -EnableChallengeRequest.

    .PARAMETER EnableChallengeRequest
    When specified, re-enables the challenge request handshake (sets challengeRequestEnabled to true).
    Cannot be combined with -SkipVerification.

    .PARAMETER WhatIf
    Shows the raw REST API call that would be made to HPE GreenLake instead of sending the request. This option is useful for understanding the inner workings of the native REST API calls used by the cmdlet.

    .EXAMPLE
    Set-HPEGLWebhook -Name "My_webhook" -NewName "Webhook for audit log events" `
     -Destination "https://hook.eu2.make.com/baea2fa0f8be4d546445c98253392058"

    Updates the webhook named "My_webhook" with a new name and destination URL.

    .EXAMPLE
    Set-HPEGLWebhook -Name "Webhook for audit log events" -Destination "https://hook.us1.make.com/wwedws2fa0f8be4d546445c98253392058"

    Updates the destination URL for the webhook named "Webhook for audit log events".

    .EXAMPLE
    Get-HPEGLWebhook | Set-HPEGLWebhook -Destination "https://hook.eu2.make.com/baea2fa0f8be4d546445c98253392058"

    Updates the destination URL for all webhooks in the workspace.

    .EXAMPLE
    "POSH_webhook_Alert", "POSH_webhook_firmwarebundle" | Set-HPEGLWebhook -Destination "https://hook.us1.make.com/wwedws"

    Updates the destination URL for two webhooks by name.

    .EXAMPLE
    $NewSecret = ConvertTo-SecureString "new-primary-secret" -AsPlainText -Force
    Set-HPEGLWebhook -Name "Webhook for audit log events" -Secret $NewSecret

    Rotates the primary shared secret for the webhook.

    .EXAMPLE
    $SecondarySecret = ConvertTo-SecureString "temp-secondary-secret" -AsPlainText -Force
    Set-HPEGLWebhook -Name "Webhook for audit log events" -SecondarySecret $SecondarySecret

    Adds a secondary shared secret to enable zero-downtime secret rotation.
    Once the receiving endpoint is updated to use the new primary secret, remove the secondary secret.

    .EXAMPLE
    $NewSecret = ConvertTo-SecureString "new-webhook-secret" -AsPlainText -Force

    # Step 1: GreenLake signs deliveries with both the current secret and the new one
    Set-HPEGLWebhook -Name "Webhook for audit log events" -SecondarySecret $NewSecret

    # Step 2: update the receiving endpoint to validate deliveries with the new secret

    # Step 3: make the new secret the primary one and remove the secondary secret
    Set-HPEGLWebhook -Name "Webhook for audit log events" -Secret $NewSecret -SecondarySecret ([securestring]::new())

    Complete zero-downtime rotation of the webhook shared secret. No delivery fails validation during the change,
    because the endpoint can always validate at least one of the two signatures.

    .EXAMPLE
    Set-HPEGLWebhook -Name "Webhook for audit log events" -SecondarySecret ([securestring]::new())

    Removes the secondary shared secret from the webhook.

    .EXAMPLE
    Set-HPEGLWebhook -Name "Webhook for audit log events" -SkipVerification

    Disables the challenge request handshake for the webhook.

    .EXAMPLE
    Set-HPEGLWebhook -Name "Webhook for audit log events" -EnableChallengeRequest

    Re-enables the challenge request handshake for the webhook.

    .INPUTS
    System.String, System.String[]
        A single string object or a list of string objects representing the webhooks's names.

    System.Collections.ArrayList
        List of webhooks from 'Get-HPEGLWebhook'.

    .OUTPUTS
    System.Collections.ArrayList
        Returns a custom status object or array of objects containing the following properties:
        * Name - Name of the webhook attempted to be set.
        * Status - Status of the modification attempt (Failed if an HTTP error occurs; Complete if successful; Warning if no action is needed).
        * Details - Additional information about the status.
        * Exception - Information about any exceptions generated during the operation.

      
   #>

    [CmdletBinding()]
    Param( 
        
        [Parameter (Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateScript({ $_.Length -lt 256 })]
        [String]$Name,

        [ValidateScript({ $_.Length -lt 256 })]
        [String]$NewName,
        
        [ValidateScript({
                if ($_ -match '^https?:\/\/[a-zA-Z0-9-\.]+\.[a-z]{2,4}(/\S*)?$') {
                    return $true
                }
                else {
                    throw "The URL '$_' is not a valid HTTP/HTTPS URL."
                }
            })]
        [String]$Destination,

        [SecureString]$Secret,

        [SecureString]$SecondarySecret,

        [Switch]$SkipVerification,

        [Switch]$EnableChallengeRequest,
        
        [Switch]$WhatIf
    ) 

    Begin {

        $Caller = (Get-PSCallStack)[1].Command

        "[{0}] Called from: '{1}'" -f $MyInvocation.InvocationName.ToString().ToUpper(), $Caller | Write-Verbose

        $SetWebhookStatus = [System.Collections.ArrayList]::new()

    }

    Process {

        "[{0}] Bound PS Parameters: `n{1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), ($PSBoundParameters | out-string) | Write-Verbose

        # Validate mutually exclusive switches
        if ($SkipVerification -and $EnableChallengeRequest) {
            $ErrorMessage = "Webhook '{0}': Parameters -SkipVerification and -EnableChallengeRequest cannot be used together. Specify only one." -f $Name
            if ($WhatIf) {
                Write-Warning "$ErrorMessage Cannot display API request."
                return
            }
            else {
                $objStatus = [pscustomobject]@{
                    Name      = $Name
                    Status    = 'Warning'
                    Details   = 'Parameters -SkipVerification and -EnableChallengeRequest cannot be used together. Specify only one.'
                    Exception = $Null
                }
                [void] $SetWebhookStatus.add($objStatus)
                return
            }
        }

        try {
            $WebhookResource = Get-HPEGLWebhook -Name $Name
            $WebhookID = $WebhookResource.id
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)

        }

        # Build object for the output
        $objStatus = [pscustomobject]@{
  
            Name      = $Name
            Status    = $Null
            Details   = $Null
            Exception = $Null
        }

        if (-not $WebhookID) {

            "[{0}] Webhook '{1}' cannot be found in the workspace." -f $MyInvocation.InvocationName.ToString().ToUpper(), $Name | Write-Verbose

            if ($WhatIf) {
                
                $ErrorMessage = "Webhook '{0}': Resource cannot be found in the workspace!" -f $Name
                Write-Warning "$ErrorMessage Cannot display API request."
                return
            }
            else {

                $objStatus.Status = "Warning"
                $objStatus.Details = "Webhook cannot be found in the workspace!"
            }
        }
        else {

            "[{0}] Webhook '{1}' found with ID: '{2}'" -f $MyInvocation.InvocationName.ToString().ToUpper(), $Name, $WebhookID | Write-Verbose

            $Uri = (Get-GLWebhooksUri) + "/" + $WebhookID

            $Payload = @{}

            if ($NewName -and $NewName -ne $WebhookResource.name) {
                $Payload.name = $NewName
            }

            if ($Destination -and $Destination -ne $WebhookResource.destination) {
                $Payload.destination = $Destination
            }

            if ($Secret) {
                $Payload.secret = [System.Net.NetworkCredential]::new('', $Secret).Password
            }

            if ($PSBoundParameters.ContainsKey('SecondarySecret')) {
                $Payload.secondarySecret = [System.Net.NetworkCredential]::new('', $SecondarySecret).Password
            }

            if ($SkipVerification) {
                $Payload.challengeRequestEnabled = $false
            }
            elseif ($EnableChallengeRequest) {
                $Payload.challengeRequestEnabled = $true
            }

            if ($Payload.Count -eq 0) {

                if ($WhatIf) {
                    $ErrorMessage = "Webhook '{0}': No changes to apply. The provided values are identical to the current webhook settings." -f $Name
                    Write-Warning "$ErrorMessage Cannot display API request."
                    return
                }

                $objStatus.Status = "Warning"
                $objStatus.Details = "No changes to apply. The provided values are identical to the current webhook settings."

            }
            else {

                # Convert the hashtable to JSON
                $jsonPayload = $Payload | ConvertTo-Json
           
                try {
               
                    $Response = Invoke-HPEGLWebRequest -Uri $Uri -method PATCH -body $jsonPayload -ContentType "application/merge-patch+json" -WhatIfBoolean $WhatIf -Verbose:$VerbosePreference    
                              
                    if (-not $WhatIf) {
                   
                        "[{0}] Webhook update raw response: `n{1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), $Response | Write-Verbose
                   
                        "[{0}] Webhook '{1}' successfully updated in the workspace" -f $MyInvocation.InvocationName.ToString().ToUpper(), $name | Write-Verbose
                   
                        $objStatus.Status = "Complete"
                        $objStatus.Details = "Webhook successfully updated."
                   
                    }
                
                }
                catch {
                
                    if (-not $WhatIf) {
                        $objStatus.Status = "Failed"
                        $objStatus.Details = if ($_.Exception.Message) { $_.Exception.Message } else { "Webhook cannot be updated!" }
                        $objStatus.Exception = $Global:HPECOMInvokeReturnData 
                    }
                }           
            }
        }


        if (-not $WhatIf) { [void] $SetWebhookStatus.add($objStatus) }

    }

    end {

        if ($SetWebhookStatus.Count -gt 0) {

            $SetWebhookStatus = Invoke-RepackageObjectWithType -RawObject $SetWebhookStatus -ObjectName "GL.objStatus.NSDE"    
            Return $SetWebhookStatus
        }


    }
}

Function Send-HPEGLWebhookTest {
    <#
   
    .SYNOPSIS
    Send a test event to a webhook's configured endpoint URL.

    .DESCRIPTION
    This Cmdlet constructs a CloudEvents-format test event and sends it directly to the destination endpoint of an existing webhook.

    The event type used in the test payload is derived from the first event subscription configured on the webhook. 
    If no subscriptions are configured, the cmdlet returns a Warning status with guidance to add subscriptions first.

    This test is useful for validating end-to-end communication between the webhook destination and your automation process.

    .PARAMETER Name 
    The name of the webhook to test.
   
    .PARAMETER WhatIf
    Shows the REST call that would be made to the webhook destination instead of sending the request. This option is useful for understanding the inner workings of the native REST API calls used by the cmdlet.

    .EXAMPLE
    Send-HPEGLWebhookTest -Name "Webhook for audit log events"

    Sends a CloudEvents-format test event to the destination endpoint of the webhook named 'Webhook for audit log events'.
    
    .EXAMPLE
    Get-HPEGLWebhook | Send-HPEGLWebhookTest

    Sends a CloudEvents-format test event to the destination endpoints of all webhooks in the workspace.

    .EXAMPLE
    "Webhook for audit log events", "Webhook for expiring subscriptions" | Send-HPEGLWebhookTest

    Sends a CloudEvents-format test event to the destination endpoints of the two named webhooks.

    .INPUTS
    System.String, System.String[]
        A single string object or a list of string objects representing the webhooks's names.

    System.Collections.ArrayList
        List of webhooks from 'Get-HPEGLWebhook'.

   .OUTPUTS
    System.Collections.ArrayList
        A custom status object or array of objects containing the following PsCustomObject keys:  
        * Name - The name of the webhook used for the sending test.
        * Status - The status of the send test attempt (Failed for HTTP error return; Complete if successful; Warning if no action is needed). 
        * Details - Additional information about the status. 
        * Exception - Information about any exceptions generated during the operation.
    
   #>

    [CmdletBinding()]
    Param( 
        
        [Parameter (Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [String]$Name,

        [Switch]$WhatIf
    ) 

    Begin {

        $Caller = (Get-PSCallStack)[1].Command

        "[{0}] Called from: '{1}'" -f $MyInvocation.InvocationName.ToString().ToUpper(), $Caller | Write-Verbose

        $SendWebhookTestStatus = [System.Collections.ArrayList]::new()

    }

    Process {

        "[{0}] Bound PS Parameters: `n{1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), ($PSBoundParameters | out-string) | Write-Verbose

        # Build object for the output
        $objStatus = [pscustomobject]@{
  
            Name      = $Name
            Status    = $Null
            Details   = $Null
            Exception = $Null
        }

        try {
            $WebhookResource = Get-HPEGLWebhook -Name $Name
            $WebhookID = $WebhookResource.id

        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)

        }

        if (-not $WebhookID) {

            "[{0}] Webhook '{1}' cannot be found in the workspace." -f $MyInvocation.InvocationName.ToString().ToUpper(), $Name | Write-Verbose

            if ($WhatIf) {
                
                $ErrorMessage = "Webhook '{0}' cannot be found in the workspace!" -f $Name
                Write-Warning "$ErrorMessage Cannot display API request."
                return
            }
            else {

                $objStatus.Status = "Warning"
                $objStatus.Details = "Webhook cannot be found in the workspace!"
            }
        }
        else {

            "[{0}] Webhook '{1}' found with ID: '{2}'. Fetching subscriptions." -f $MyInvocation.InvocationName.ToString().ToUpper(), $Name, $WebhookID | Write-Verbose

            $Destination = $WebhookResource.destination

            # Get subscriptions to find the event type for the test payload
            try {
                $Subscriptions = Get-HPEGLWebhookSubscription -WebhookName $Name
            }
            catch {
                $PSCmdlet.ThrowTerminatingError($_)
            }

            if (-not $Subscriptions) {

                "[{0}] No event subscriptions found for webhook '{1}'." -f $MyInvocation.InvocationName.ToString().ToUpper(), $Name | Write-Verbose

                if ($WhatIf) {
                    $ErrorMessage = "Webhook '{0}': No event subscriptions are configured. Add subscriptions using Add-HPEGLWebhookSubscription before sending a test." -f $Name
                    Write-Warning "$ErrorMessage Cannot display API request."
                    return
                }
                else {
                    $objStatus.Status = "Warning"
                    $objStatus.Details = "No event subscriptions are configured for this webhook. Add subscriptions using Add-HPEGLWebhookSubscription before sending a test."
                }
            }
            else {

                # Use the first subscription's event type for the test payload
                $EventType = $Subscriptions | Select-Object -First 1 -ExpandProperty eventType

                "[{0}] Using event type '{1}' for test payload. Destination: '{2}'." -f $MyInvocation.InvocationName.ToString().ToUpper(), $EventType, $Destination | Write-Verbose

                # Build a CloudEvents-format test event payload
                $TestEventId  = [System.Guid]::NewGuid().ToString()
                $TestEventNow = (Get-Date).ToUniversalTime()
                $TestEventIso = $TestEventNow.ToString("o")
                $TestEpochMs  = [long](($TestEventNow - [datetime]'1970-01-01T00:00:00Z').TotalMilliseconds)

                if ($EventType -like "com.hpe.greenlake.audit-log.*") {

                    $WorkspaceId   = $Global:HPEGreenLakeSession.workspaceId
                    $WorkspaceName = $Global:HPEGreenLakeSession.workspace
                    $Username      = $Global:HPEGreenLakeSession.username

                    $EventObject = [ordered]@{
                        specversion     = "1.0"
                        id              = $TestEventId
                        source          = "//global.api.greenlake.hpe.com/audit-log"
                        type            = $EventType
                        datacontenttype = "application/json"
                        dataschema      = "https://developer.greenlake.hpe.com/docs/greenlake/services/audit-logs/public/catalog/audit-log-event-latest/paths/Audit%20Log%20Created/post/"
                        time            = $TestEventIso
                        subject         = ($WorkspaceId -replace '-', '').ToLower().PadRight(32, '0').Substring(0, 32)
                        data            = [ordered]@{
                            id          = $TestEventId
                            user        = @{ username = $Username }
                            workspace   = @{
                                id             = ($WorkspaceId -replace '-', '').ToLower().PadRight(32, '0').Substring(0, 32)
                                workspace_name = $WorkspaceName
                                workspace_type = $null
                            }
                            application = @{ id = "00000000-0000-0000-0000-000000000000" }
                            category    = "user_management"
                            description = "HPECOMCmdlets Send-HPEGLWebhookTest: test audit log event. User $Username logged out."
                            created_at  = $TestEpochMs
                            updated_at  = $TestEpochMs
                            additional_info = @{
                                ip_address     = "0.0.0.0"
                                account_name   = $WorkspaceName
                                ip_address_str = "0.0.0.0"
                            }
                            has_details = $false
                        }
                    }
                }
                elseif ($EventType -like "com.hpe.greenlake.subscriptions.*") {

                    $EventObject = [ordered]@{
                        specversion     = "1.0"
                        id              = $TestEventId
                        source          = "//global.api.greenlake.hpe.com/subscriptions"
                        type            = $EventType
                        datacontenttype = "application/json"
                        time            = $TestEventIso
                        data            = [ordered]@{
                            id              = $TestEventId
                            subscription_id = "00000000-0000-0000-0000-000000000000"
                            quantity        = 1
                            expiration_date = $TestEventNow.AddDays(30).ToString("o")
                            description     = "HPECOMCmdlets Send-HPEGLWebhookTest: test subscription expiry event."
                        }
                    }
                }
                else {

                    $EventObject = [ordered]@{
                        specversion     = "1.0"
                        id              = $TestEventId
                        source          = "//global.api.greenlake.hpe.com/test"
                        type            = $EventType
                        datacontenttype = "application/json"
                        time            = $TestEventIso
                        data            = @{
                            testEvent = $true
                            message   = "HPECOMCmdlets Send-HPEGLWebhookTest: test event."
                        }
                    }
                }

                $jsonPayload = ConvertTo-Json $EventObject -Depth 5

                "[{0}] Webhook test payload: `n{1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), $jsonPayload | Write-Verbose

                try {

                    if ($WhatIf) {

                        Invoke-RestMethodWhatIf -Uri $Destination -Method POST -Body $jsonPayload -ContentType "application/json" -Cmdlet Invoke-RestMethod

                    }
                    else {

                        $Response = Invoke-RestMethod -Uri $Destination -Method POST -Body $jsonPayload -ContentType "application/json"
                    }

                    if (-not $WhatIf) {

                        "[{0}] Webhook test raw response: `n{1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), $Response | Write-Verbose

                        "[{0}] Webhook '{1}' test event successfully sent to '{2}'." -f $MyInvocation.InvocationName.ToString().ToUpper(), $Name, $Destination | Write-Verbose

                        $objStatus.Status = "Complete"
                        $objStatus.Details = "Test event of type '$EventType' successfully sent to '$Destination'."

                    }

                }
                catch {

                    $errorResponse = $_.Exception.Response

                    if (-not $WhatIf -and $errorResponse -and $errorResponse.StatusCode -eq 410) {
                        $objStatus.Status = "Failed"
                        $objStatus.Details = if ($_.Exception.Message) { $_.Exception.Message } else { "Error: The destination webhook '$Destination' is no longer available!" }
                        $objStatus.Exception = $_.Exception.message
                    }
                    elseif (-not $WhatIf) {
                        $objStatus.Status = "Failed"
                        $objStatus.Details = if ($_.Exception.Message) { $_.Exception.Message } else { "Test event could not be sent to '$Destination'!" }
                        $objStatus.Exception = $_.Exception.message
                    }
                }
            }
        }

        if (-not $WhatIf) { [void] $SendWebhookTestStatus.add($objStatus) }

    }


    end {

        if ($SendWebhookTestStatus.Count -gt 0) {

            $SendWebhookTestStatus = Invoke-RepackageObjectWithType -RawObject $SendWebhookTestStatus -ObjectName "GL.objStatus.NSDE"    
            Return $SendWebhookTestStatus
        }


    }
}

Function Remove-HPEGLWebhook {
    <#
    .SYNOPSIS
    Removes a webhook resource from the workspace.

    .DESCRIPTION
    This Cmdlet removes a webhook resource from the workspace using its name property.

    Before attempting removal, the cmdlet checks whether any event subscriptions are still associated with the webhook.
    If subscriptions exist, the removal is blocked and a Warning status is returned, because the HPE GreenLake API does not allow deleting a webhook that has active subscriptions.
    Use 'Remove-HPEGLWebhookSubscription' to remove all subscriptions first, then retry the removal.

    .PARAMETER Name 
    The name of the webhook to remove. 

    .PARAMETER WhatIf
    Displays the raw REST API call that would be made to HPE GreenLake instead of executing the request. This option is useful for understanding the inner workings of the native REST API calls used by the cmdlet.

    .EXAMPLE
    Remove-HPEGLWebhook -Name "Webhook for server alerts" 
    
    Removes the webhook named 'Webhook for server alerts' from the workspace.

    .EXAMPLE
    Get-HPEGLWebhook -Name "Webhook for server alerts" | Remove-HPEGLWebhook 

    Removes the webhook named 'Webhook for server alerts' from the workspace.

    .EXAMPLE
    Get-HPEGLWebhook | Remove-HPEGLWebhook 

    Removes all webhooks from the workspace.

    .EXAMPLE
    "POSH_webhook_Alert", "POSH_webhook_firmwarebundle" | Remove-HPEGLWebhook 
    
    Removes the webhooks named 'POSH_webhook_Alert' and 'POSH_webhook_firmwarebundle' from the workspace.

    .INPUTS
    System.String, System.String[]
        A single string object or a list of string objects representing the webhooks's names.

    System.Collections.ArrayList
        A list of webhooks retrieved from 'Get-HPEGLWebhook'. 

    .OUTPUTS
    System.Collections.ArrayList
        A custom status object or array of objects containing the following properties:  
        * Name - The name of the webhook attempted to be removed.
        * Status - The status of the removal attempt (Failed for HTTP error; Complete if removal is successful; Warning if no action is needed).
        * Details - Additional information about the status.
        * Exception - Information about any exceptions generated during the operation.
    
   #>

    [CmdletBinding()]
    Param( 

        [Parameter (Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [String]$Name,

        [Switch]$WhatIf
    ) 

    Begin {

        $Caller = (Get-PSCallStack)[1].Command

        "[{0}] Called from: '{1}'" -f $MyInvocation.InvocationName.ToString().ToUpper(), $Caller | Write-Verbose

        $RemoveWebhookStatus = [System.Collections.ArrayList]::new()
        
    }
    
    Process {
        
        "[{0}] Bound PS Parameters: `n{1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), ($PSBoundParameters | out-string) | Write-Verbose
              
        try {
            $WebhookResource = Get-HPEGLWebhook -Name $Name
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
            
        }
        
        # Build object for the output
        $objStatus = [pscustomobject]@{
            
            Name      = $Name
            Status    = $Null
            Details   = $Null
            Exception = $Null
        }
        
        $WebhookID = $WebhookResource.id

        
        if (-not $WebhookID) {

            if ($WhatIf) {
                
                $ErrorMessage = "Webhook '{0}': Resource cannot be found in the workspace!" -f $Name
                Write-Warning "$ErrorMessage Cannot display API request."
                return

            }
            else {

                $objStatus.Status = "Warning"
                $objStatus.Details = "Webhook cannot be found in the workspace!"

            }

        }
        else {

            # Pre-check: block removal if active subscriptions exist
            try {
                $Subscriptions = Get-HPEGLWebhookSubscription -WebhookName $Name
            }
            catch {
                $PSCmdlet.ThrowTerminatingError($_)
            }

            if ($Subscriptions) {
                $SubCount = @($Subscriptions).Count
                $ErrorMessage = "Webhook '{0}': Cannot be removed because it has {1} active event subscription{2}. Remove all subscriptions first using Remove-HPEGLWebhookSubscription, then retry." -f $Name, $SubCount, $(if ($SubCount -gt 1) { 's' } else { '' })
                "[{0}] {1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), $ErrorMessage | Write-Verbose

                if ($WhatIf) {
                    Write-Warning "$ErrorMessage Cannot display API request."
                    return
                }
                else {
                    $objStatus.Status = "Warning"
                    $objStatus.Details = $ErrorMessage
                }
            }
            else {

            $Uri = (Get-GLWebhooksUri) + "/" + $WebhookID

            # Removal task  
            try {
                $Response = Invoke-HPEGLWebRequest -Uri $Uri -method DELETE -WhatIfBoolean $WhatIf -Verbose:$VerbosePreference    

                if (-not $WhatIf) {

                    "[{0}] Webhook removal raw response: `n{1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), $Response | Write-Verbose

                    "[{0}] Webhook '{1}' successfully deleted from the workspace" -f $MyInvocation.InvocationName.ToString().ToUpper(), $name | Write-Verbose
                    
                    $objStatus.Status = "Complete"
                    $objStatus.Details = "Webhook successfully deleted."

                }

            }
            catch {

                if (-not $WhatIf) {
                    $objStatus.Status = "Failed"
                    $objStatus.Details = if ($_.Exception.Message) { $_.Exception.Message } else { "Webhook cannot be deleted!" }
                    $objStatus.Exception = $Global:HPECOMInvokeReturnData 
                }
            }           

            } # end else (no subscriptions)
        }
        if (-not $WhatIf) { [void] $RemoveWebhookStatus.add($objStatus) }

    }

    end {

        if ($RemoveWebhookStatus.Count -gt 0) {

            $RemoveWebhookStatus = Invoke-RepackageObjectWithType -RawObject $RemoveWebhookStatus -ObjectName "GL.objStatus.NSDE"    
            Return $RemoveWebhookStatus
        }


    }
}

Function Get-HPEGLWebhookSubscription {
    <#
    .SYNOPSIS
    Retrieve event subscriptions in the workspace.

    .DESCRIPTION
    This Cmdlet retrieves event subscriptions configured in the workspace.
    Optionally filter by webhook name to show only subscriptions for a specific webhook.

    .PARAMETER WebhookName
    An optional parameter to filter subscriptions by a specific webhook name.

    .PARAMETER WhatIf
    Shows the raw REST API call that would be made to HPE GreenLake instead of sending the request. This option is useful for understanding the inner workings of the native REST API calls used by the cmdlet.

    .EXAMPLE
    Get-HPEGLWebhookSubscription

    Returns all event subscriptions in the workspace.

    .EXAMPLE
    Get-HPEGLWebhookSubscription -WebhookName "Webhook for audit log events"

    Returns all event subscriptions associated with the webhook named 'Webhook for audit log events'.

    .INPUTS
    None. You cannot pipe objects to this Cmdlet.

   #>
    [CmdletBinding()]
    Param(

        [ValidateNotNullOrEmpty()]
        [String]$WebhookName,

        [Switch]$WhatIf

    )

    Begin {

        $Caller = (Get-PSCallStack)[1].Command

        "[{0}] Called from: {1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), $Caller | Write-Verbose

    }

    Process {

        "[{0}] Bound PS Parameters: {1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), ($PSBoundParameters | out-string) | Write-Verbose

        $Uri = Get-GLSubscriptionsUri

        if ($WebhookName) {

            try {
                $WebhookResource = Get-HPEGLWebhook -Name $WebhookName
                $WebhookID = $WebhookResource.id
            }
            catch {
                $PSCmdlet.ThrowTerminatingError($_)
            }

            if (-not $WebhookID) {
                "[{0}] Webhook '{1}' cannot be found in the workspace." -f $MyInvocation.InvocationName.ToString().ToUpper(), $WebhookName | Write-Verbose
                return
            }

            $encodedFilter = [uri]::EscapeDataString("webhookId eq '$WebhookID'")
            $Uri = $Uri + "?filter=" + $encodedFilter

        }

        try {
            [Array]$CollectionList = Invoke-HPEGLWebRequest -Method Get -Uri $Uri -WhatIfBoolean $WhatIf -Verbose:$VerbosePreference -ErrorAction Stop
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }

        $ReturnData = @()

        if ($Null -ne $CollectionList) {

            # Enrich each subscription with the webhook name
            if ($WebhookName) {
                # Already filtered by webhook — all subscriptions belong to the same webhook
                foreach ($sub in $CollectionList) {
                    $sub | Add-Member -NotePropertyName 'webhookName' -NotePropertyValue $WebhookName -Force
                }
            }
            else {
                # Build a webhook ID → name lookup to resolve names for all subscriptions
                $WebhookLookup = @{}
                try {
                    $AllWebhooks = Get-HPEGLWebhook
                    foreach ($wh in $AllWebhooks) {
                        $WebhookLookup[$wh.id] = $wh.name
                    }
                }
                catch { }

                foreach ($sub in $CollectionList) {
                    $whId = $sub.webhook.resourceUri -replace '.*/webhooks/', ''
                    $sub | Add-Member -NotePropertyName 'webhookName' -NotePropertyValue ($WebhookLookup[$whId]) -Force
                }
            }

            $ReturnData = Invoke-RepackageObjectWithType -RawObject $CollectionList -ObjectName "GL.WebhookSubscriptions"
            $ReturnData = $ReturnData | Sort-Object webhookName, friendlyName
            return $ReturnData

        }
        else {

            return

        }
    }
}

Function Add-HPEGLWebhookSubscription {
    <#
    .SYNOPSIS
    Adds one or more event subscriptions to a webhook in the workspace.

    .DESCRIPTION
    This Cmdlet subscribes a webhook to one or more event types, enabling the webhook to receive events of those types.
    An optional event filter can be specified to limit which events are delivered using OData-style filter expressions.

    Creating a working webhook is a two-step process:
    1. Create the webhook endpoint with New-HPEGLWebhook.
    2. Subscribe the webhook to the event types it must receive with Add-HPEGLWebhookSubscription.

    Up to 5 event subscriptions can be configured per webhook. Event types that would exceed this limit, or that are
    already subscribed, are reported with a 'Warning' status and are not sent.

    .PARAMETER WebhookName
    Specifies the name of the webhook to subscribe to the event.

    .PARAMETER EventType
    Specifies one or more event types to subscribe to, either as friendly names or as full event types.
    Each event type creates its own subscription and returns its own status.

    Friendly names for the two event types currently published by HPE GreenLake (tab completion available):
    - 'Audit log created'      -> 'com.hpe.greenlake.audit-log.v1.logs.created'
    - 'Expiring subscriptions' -> 'com.hpe.greenlake.subscriptions.v1.expiring-subscriptions'

    Full event type names can also be entered, so that event types HPE adds later can be used without a module update.
    Full names follow the pattern 'com.hpe.greenlake.<api-group>.<version>.<resource>.<event>'.
    HPE GreenLake validates the event type and rejects any type that is not published for your workspace.

    Note: -EventFilter does not create new event types; it only narrows which events of the selected type are delivered.

    .PARAMETER EventFilter
    An optional OData-style filter expression to control which events are delivered to the webhook.
    The filter applies to the properties of the event data (nested properties use '/', e.g. user/username).
    Examples:
    - "quantity lt 10"                                        (expiring subscriptions)
    - "category eq 'user_management'"                         (audit log created)
    - "user/username eq 'admin@company.com'"                  (audit log created)
    - "not contains(description, 'logged')"                   (audit log created)
    Leave blank to receive all events of the specified event type.
    When several event types are specified, the same filter is applied to each of them.

    Audit log events are very frequent (every sign-in and sign-out is an event), so a filter is recommended.
    Useful audit log properties: category (e.g. 'user_management'), description (e.g. 'User john@company.com logged out'),
    user/username and application/id.

    .PARAMETER WhatIf
    Shows the raw REST API call that would be made to HPE GreenLake instead of sending the request. This option is useful for understanding the inner workings of the native REST API calls used by the cmdlet.

    .EXAMPLE
    $Secret = ConvertTo-SecureString "my-webhook-secret" -AsPlainText -Force
    New-HPEGLWebhook -Name "Webhook for audit log events" `
    -Destination "https://hook.eu2.make.com/baea2fa0f8be4d546445c98253392058" `
    -Secret $Secret `
    -AuthenticationType "No authentication"

    Add-HPEGLWebhookSubscription -WebhookName "Webhook for audit log events" -EventType 'Audit log created'

    Creates a webhook (step 1), then subscribes it to audit log created events (step 2) so that it starts receiving events.

    .EXAMPLE
    Add-HPEGLWebhookSubscription -WebhookName "Webhook for audit log events" -EventType 'Audit log created'

    Subscribes the webhook to receive all audit log created events.

    .EXAMPLE
    Add-HPEGLWebhookSubscription -WebhookName "Webhook for audit log events" `
    -EventType "com.hpe.greenlake.audit-log.v1.logs.created"

    Same as the previous example, using the full event type.

    .EXAMPLE
    Add-HPEGLWebhookSubscription -WebhookName "Webhook for platform events" -EventType 'Audit log created', 'Expiring subscriptions'

    Subscribes the webhook to two event types in a single call. One status object is returned per event type.

    .EXAMPLE
    Add-HPEGLWebhookSubscription -WebhookName "Webhook for platform events" -EventType 'Expiring subscriptions'
    Add-HPEGLWebhookSubscription -WebhookName "Webhook for platform events" -EventType 'Audit log created' -EventFilter "category eq 'user_management'"

    Subscribes the same webhook to two event types with different filters: all expiring subscription events,
    and only the user management audit log events.
    Use one call per event type when the filters differ, because -EventFilter applies to every event type of a call.

    .EXAMPLE
    Add-HPEGLWebhookSubscription -WebhookName "Webhook for subscription alerts" `
    -EventType 'Expiring subscriptions' `
    -EventFilter "quantity lt 10"

    Subscribes the webhook to receive expiring subscription events where the subscription quantity is less than 10 (i.e., running low).

    .EXAMPLE
    Add-HPEGLWebhookSubscription -WebhookName "Webhook for audit log events" `
    -EventType 'Audit log created' `
    -EventFilter "not contains(description, 'logged in') and not contains(description, 'logged out')"

    Subscribes the webhook to audit log events but drops the sign-in and sign-out events, which make up most of the audit log traffic.

    .EXAMPLE
    Add-HPEGLWebhookSubscription -WebhookName "Webhook for audit log events" `
    -EventType 'Audit log created' `
    -EventFilter "category eq 'user_management' and not contains(description, 'logged')"

    Receives only user management audit events (e.g. user invited or deleted, role assigned or removed), without sign-in and sign-out events.

    .EXAMPLE
    Add-HPEGLWebhookSubscription -WebhookName "Webhook for audit log events" `
    -EventType 'Audit log created' `
    -EventFilter "user/username eq 'admin@company.com'"

    Receives only the audit events generated by a specific user, for example to monitor a sensitive or shared account.

    .EXAMPLE
    Add-HPEGLWebhookSubscription -WebhookName "Webhook for audit log events" `
    -EventType 'Audit log created' `
    -EventFilter "contains(description, 'deleted') or contains(description, 'removed')"

    Receives only audit events describing a deletion or removal, to be alerted of destructive changes in the workspace.

    .INPUTS
    None. You cannot pipe objects to this Cmdlet.

    .OUTPUTS
    System.Collections.ArrayList
        A custom status object or array of objects (one per event type) containing the following PsCustomObject keys:
        * Name - Name of the webhook for which the subscription was attempted
        * Status - Status of the operation (Failed for http error return; Complete if successful; Warning if no action is needed)
        * Details - More information about the status
        * Exception - Information about any exceptions generated during the operation.

   #>

    [CmdletBinding()]
    Param(

        [Parameter (Mandatory)]
        [ValidateNotNullOrEmpty()]
        [String]$WebhookName,

        [Parameter (Mandatory)]
        [ArgumentCompleter({
                param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
                # Suggestions only: full event type names are still accepted for event types HPE may add later.
                # Keep in sync with $script:GLWebhookEventTypes (completers do not run in the module scope).
                $map = [ordered]@{
                    'Audit log created'      = 'com.hpe.greenlake.audit-log.v1.logs.created'
                    'Expiring subscriptions' = 'com.hpe.greenlake.subscriptions.v1.expiring-subscriptions'
                }
                $word = $wordToComplete.Trim("'`"")
                $map.GetEnumerator() | Where-Object { $_.Key -like "$word*" } | ForEach-Object {
                    [System.Management.Automation.CompletionResult]::new("'$($_.Key)'", $_.Key, 'ParameterValue', $_.Value)
                }
            })]
        [ValidateNotNullOrEmpty()]
        [String[]]$EventType,

        [ValidateNotNullOrEmpty()]
        [String]$EventFilter,

        [Switch]$WhatIf

    )

    Begin {

        $Caller = (Get-PSCallStack)[1].Command

        "[{0}] Called from: '{1}'" -f $MyInvocation.InvocationName.ToString().ToUpper(), $Caller | Write-Verbose

        $AddSubscriptionStatus = [System.Collections.ArrayList]::new()
        $MaxSubscriptionsPerWebhook = 5

        # Resolve friendly names to full event types and drop duplicates
        $ResolvedEventTypes = [System.Collections.ArrayList]::new()
        foreach ($_EventType in $EventType) {
            if ($script:GLWebhookEventTypes.Contains($_EventType)) {
                "[{0}] Event type '{1}' resolved to '{2}'" -f $MyInvocation.InvocationName.ToString().ToUpper(), $_EventType, $script:GLWebhookEventTypes[$_EventType] | Write-Verbose
                $_EventType = $script:GLWebhookEventTypes[$_EventType]
            }
            if ($ResolvedEventTypes -notcontains $_EventType) {
                [void]$ResolvedEventTypes.Add($_EventType)
            }
        }

    }

    Process {

        "[{0}] Bound PS Parameters: `n{1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), ($PSBoundParameters | out-string) | Write-Verbose

        try {
            $WebhookResource = Get-HPEGLWebhook -Name $WebhookName
            $WebhookID = $WebhookResource.id
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }

        if (-not $WebhookID) {

            if ($WhatIf) {
                Write-Warning "Webhook '$WebhookName': Resource cannot be found in the workspace! Cannot display API request."
                return
            }

            [void] $AddSubscriptionStatus.add([pscustomobject]@{
                    Name      = $WebhookName
                    Status    = "Warning"
                    Details   = "Webhook cannot be found in the workspace!"
                    Exception = $Null
                })
            return
        }

        $WebhookResourceUri = $WebhookResource.resourceUri

        try {
            $ExistingSubscriptions = @(Get-HPEGLWebhookSubscription -WebhookName $WebhookName)
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }

        $SubscriptionCount = $ExistingSubscriptions.Count
        $Uri = Get-GLSubscriptionsUri

        foreach ($_EventType in $ResolvedEventTypes) {

            $objStatus = [pscustomobject]@{
                Name      = $WebhookName
                Status    = $Null
                Details   = $Null
                Exception = $Null
            }

            $_ExistingSubscription = $ExistingSubscriptions | Where-Object { $_.eventType -ieq $_EventType } | Select-Object -First 1

            if ($_ExistingSubscription) {

                $_ExistingFilter = "$($_ExistingSubscription.eventFilter)"

                if ($_ExistingFilter -eq "$EventFilter") {
                    $ErrorMessage = "A subscription for event type '$_EventType' already exists on this webhook! No action needed."
                }
                else {
                    # Same event type with a different filter: the requested filter is NOT applied
                    $_ExistingFilterText = if ($_ExistingFilter) { "filter `"$_ExistingFilter`"" } else { "no filter" }
                    $ErrorMessage = "A subscription for event type '$_EventType' already exists on this webhook with $_ExistingFilterText, so the requested filter was not applied! To change the filter, remove the subscription with Remove-HPEGLWebhookSubscription, then add it again."
                }
                "[{0}] {1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), $ErrorMessage | Write-Verbose

                if ($WhatIf) {
                    Write-Warning "Webhook '$WebhookName': $ErrorMessage Cannot display API request."
                    continue
                }

                $objStatus.Status = "Warning"
                $objStatus.Details = $ErrorMessage
            }
            elseif ($SubscriptionCount -ge $MaxSubscriptionsPerWebhook) {

                $ErrorMessage = "Cannot subscribe to event type '$_EventType': the webhook already has the maximum of $MaxSubscriptionsPerWebhook event subscriptions!"
                "[{0}] {1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), $ErrorMessage | Write-Verbose

                if ($WhatIf) {
                    Write-Warning "Webhook '$WebhookName': $ErrorMessage Cannot display API request."
                    continue
                }

                $objStatus.Status = "Warning"
                $objStatus.Details = $ErrorMessage
            }
            else {

                $payloadObj = @{
                    eventType = $_EventType
                    webhook   = @{ resourceUri = $WebhookResourceUri }
                }

                if ($EventFilter) {
                    $payloadObj.eventFilter = $EventFilter
                }

                $payload = ConvertTo-Json @($payloadObj) -Depth 5

                try {
                    $Response = Invoke-HPEGLWebRequest -Uri $Uri -Method POST -Body $payload -WhatIfBoolean $WhatIf -Verbose:$VerbosePreference

                    # Count it even with -WhatIf so the subscription limit is previewed accurately
                    $SubscriptionCount++

                    if (-not $WhatIf) {

                        "[{0}] Subscription creation raw response: `n{1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), $Response | Write-Verbose

                        "[{0}] Subscription for event type '{1}' successfully added to webhook '{2}'" -f $MyInvocation.InvocationName.ToString().ToUpper(), $_EventType, $WebhookName | Write-Verbose

                        $objStatus.Status = "Complete"
                        $objStatus.Details = "Subscription for event type '$_EventType' successfully added to the webhook."
                    }
                }
                catch {

                    if (-not $WhatIf) {
                        $objStatus.Status = "Failed"
                        $objStatus.Details = if ($_.Exception.Message) { $_.Exception.Message } else { "Subscription for event type '$_EventType' cannot be created!" }
                        $objStatus.Exception = $Global:HPECOMInvokeReturnData
                    }
                }
            }

            if (-not $WhatIf) { [void] $AddSubscriptionStatus.add($objStatus) }
        }

    }

    end {

        if ($AddSubscriptionStatus.Count -gt 0) {

            $AddSubscriptionStatus = Invoke-RepackageObjectWithType -RawObject $AddSubscriptionStatus -ObjectName "GL.objStatus.NSDE"
            Return $AddSubscriptionStatus
        }

    }
}

Function Remove-HPEGLWebhookSubscription {
    <#
    .SYNOPSIS
    Removes event subscriptions from a webhook in the workspace.

    .DESCRIPTION
    This Cmdlet removes one or more event type subscriptions from a webhook.
    If no EventType is specified, all subscriptions for the webhook are removed.

    .PARAMETER WebhookName
    Specifies the name of the webhook from which to remove the subscription.

    .PARAMETER EventType
    Specifies one or more event type subscriptions to remove, either as friendly names or as full event types.
    One status object is returned per event type.

    Friendly names for the two event types currently published by HPE GreenLake:
    - 'Audit log created'      -> 'com.hpe.greenlake.audit-log.v1.logs.created'
    - 'Expiring subscriptions' -> 'com.hpe.greenlake.subscriptions.v1.expiring-subscriptions'

    Full event type names can also be entered, so that event types HPE adds later can be used without a module update.
    Tab completion lists the event types subscribed on the webhook specified by -WebhookName.
    If not provided, all subscriptions for the webhook are removed.

    .PARAMETER WhatIf
    Shows the raw REST API call that would be made to HPE GreenLake instead of sending the request. This option is useful for understanding the inner workings of the native REST API calls used by the cmdlet.

    .EXAMPLE
    Remove-HPEGLWebhookSubscription -WebhookName "Webhook for audit log events" -EventType 'Audit log created'

    Removes the audit log subscription from the webhook named 'Webhook for audit log events'.

    .EXAMPLE
    Remove-HPEGLWebhookSubscription -WebhookName "Webhook for audit log events"

    Removes all event subscriptions from the webhook named 'Webhook for audit log events'.

    .EXAMPLE
    Get-HPEGLWebhook | Remove-HPEGLWebhookSubscription

    Removes all event subscriptions from all webhooks in the workspace.

    .EXAMPLE
    "POSH_GL_webhook_audit-log", "POSH_GL_webhook_subscriptions" | Remove-HPEGLWebhookSubscription

    Removes all event subscriptions from the two named webhooks.

    .INPUTS
    System.String, System.String[]
        A single string object or a list of string objects representing webhook names.

    System.Collections.ArrayList
        List of webhooks from 'Get-HPEGLWebhook'.

    .OUTPUTS
    System.Collections.ArrayList
        A custom status object or array of objects containing the following PsCustomObject keys:
        * Name - Name of the webhook
        * Status - Status of the removal attempt (Failed for http error; Complete if successful; Warning if no action is needed)
        * Details - Additional information about the status
        * Exception - Information about any exceptions generated during the operation.

   #>

    [CmdletBinding()]
    Param(

        [Parameter (Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('name')]
        [ValidateNotNullOrEmpty()]
        [String]$WebhookName,

        [ArgumentCompleter({
                param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
                try {
                    if ($fakeBoundParameters.ContainsKey('WebhookName')) {
                        $word = $wordToComplete.Trim("'`"")
                        # Keep in sync with $script:GLWebhookEventTypes (completers do not run in the module scope).
                        $map = [ordered]@{
                            'Audit log created'      = 'com.hpe.greenlake.audit-log.v1.logs.created'
                            'Expiring subscriptions' = 'com.hpe.greenlake.subscriptions.v1.expiring-subscriptions'
                        }
                        $eventTypes = (Get-HPEGLWebhookSubscription -WebhookName $fakeBoundParameters['WebhookName'] -Verbose:$false -ErrorAction SilentlyContinue).eventType | Sort-Object -Unique
                        foreach ($eventType in $eventTypes) {
                            # Prefer the friendly name when one exists for the subscribed event type
                            $friendlyName = $map.GetEnumerator() | Where-Object Value -eq $eventType | Select-Object -First 1 -ExpandProperty Key
                            $name = if ($friendlyName) { $friendlyName } else { $eventType }
                            if ($name -like "$word*") {
                                $completionText = if ($name -match '\s') { "'$name'" } else { $name }
                                [System.Management.Automation.CompletionResult]::new($completionText, $name, 'ParameterValue', $eventType)
                            }
                        }
                    }
                }
                catch { @() }
            })]
        [ValidateNotNullOrEmpty()]
        [String[]]$EventType,

        [Switch]$WhatIf

    )

    Begin {

        $Caller = (Get-PSCallStack)[1].Command

        "[{0}] Called from: '{1}'" -f $MyInvocation.InvocationName.ToString().ToUpper(), $Caller | Write-Verbose

        $RemoveSubscriptionStatus = [System.Collections.ArrayList]::new()

        # Resolve friendly names to full event types and drop duplicates
        $ResolvedEventTypes = [System.Collections.ArrayList]::new()
        foreach ($_EventType in $EventType) {
            if ($script:GLWebhookEventTypes.Contains($_EventType)) {
                "[{0}] Event type '{1}' resolved to '{2}'" -f $MyInvocation.InvocationName.ToString().ToUpper(), $_EventType, $script:GLWebhookEventTypes[$_EventType] | Write-Verbose
                $_EventType = $script:GLWebhookEventTypes[$_EventType]
            }
            if ($ResolvedEventTypes -notcontains $_EventType) {
                [void]$ResolvedEventTypes.Add($_EventType)
            }
        }

    }

    Process {

        "[{0}] Bound PS Parameters: `n{1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), ($PSBoundParameters | out-string) | Write-Verbose

        try {
            $AllSubscriptions = @(Get-HPEGLWebhookSubscription -WebhookName $WebhookName)
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }

        # One target per requested event type, or a single target covering all subscriptions of the webhook
        if ($ResolvedEventTypes.Count -gt 0) {
            $Targets = foreach ($_EventType in $ResolvedEventTypes) {
                [pscustomobject]@{ EventType = $_EventType; Subscriptions = @($AllSubscriptions | Where-Object { $_.eventType -ieq $_EventType }) }
            }
        }
        else {
            $Targets = @([pscustomobject]@{ EventType = $Null; Subscriptions = $AllSubscriptions })
        }

        foreach ($Target in $Targets) {

            $objStatus = [pscustomobject]@{
                Name      = $WebhookName
                Status    = $Null
                Details   = $Null
                Exception = $Null
            }

            $_EventType = $Target.EventType
            $Subscriptions = $Target.Subscriptions

            if ($Subscriptions.Count -eq 0) {

                $msgPart = if ($_EventType) { "for event type '$_EventType'" } else { "(any)" }

                if ($WhatIf) {
                    Write-Warning "Webhook '$WebhookName': No subscription $msgPart found in the workspace! Cannot display API request."
                    continue
                }

                $objStatus.Status = "Warning"
                $objStatus.Details = "No subscription $msgPart found for this webhook."
            }
            else {

                foreach ($Subscription in $Subscriptions) {

                    $SubscriptionUri = (Get-GLSubscriptionsUri) + "?id=" + $Subscription.id

                    try {
                        Invoke-HPEGLWebRequest -Uri $SubscriptionUri -Method DELETE -WhatIfBoolean $WhatIf -Verbose:$VerbosePreference | Out-Null
                    }
                    catch {

                        if (-not $WhatIf) {
                            $objStatus.Status = "Failed"
                            $objStatus.Details = if ($_.Exception.Message) { $_.Exception.Message } else { "Subscription '$($Subscription.eventType)' cannot be removed!" }
                            $objStatus.Exception = $Global:HPECOMInvokeReturnData
                        }
                    }
                }

                if (-not $WhatIf -and (-not $objStatus.Status)) {
                    $removedMsg = if ($_EventType) { "Subscription for event type '$_EventType' successfully removed." } else { "$($Subscriptions.Count) subscription(s) successfully removed." }
                    $objStatus.Status = "Complete"
                    $objStatus.Details = $removedMsg
                    "[{0}] {1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), $removedMsg | Write-Verbose
                }
            }

            if (-not $WhatIf) { [void] $RemoveSubscriptionStatus.add($objStatus) }
        }

    }

    end {

        if ($RemoveSubscriptionStatus.Count -gt 0) {

            $RemoveSubscriptionStatus = Invoke-RepackageObjectWithType -RawObject $RemoveSubscriptionStatus -ObjectName "GL.objStatus.NSDE"
            Return $RemoveSubscriptionStatus
        }

    }
}

Function Confirm-HPEGLWebhookEndpoint {
    <#
    .SYNOPSIS
    Verifies that the webhook endpoint URL is accessible and ready to receive events.

    .DESCRIPTION
    This Cmdlet verifies the destination endpoint of an existing webhook to confirm it is reachable
    and the receiving server is properly configured to accept webhook requests from HPE GreenLake.

    This is useful to validate a webhook endpoint after creation or after making changes to the destination server.

    .PARAMETER Name 
    The name of the webhook whose endpoint to verify.

    .PARAMETER WhatIf
    Shows the raw REST API call that would be made to HPE GreenLake instead of sending the request. This option is useful for understanding the inner workings of the native REST API calls used by the cmdlet.

    .EXAMPLE
    Confirm-HPEGLWebhookEndpoint -Name "Webhook for audit log events"

    Verifies the destination endpoint of the webhook named 'Webhook for audit log events'.

    .EXAMPLE
    Get-HPEGLWebhook | Confirm-HPEGLWebhookEndpoint

    Verifies the destination endpoints of all webhooks in the workspace.

    .EXAMPLE
    "Webhook for audit log events", "Webhook for subscription alerts" | Confirm-HPEGLWebhookEndpoint

    Verifies the destination endpoints of the two named webhooks.

    .INPUTS
    System.String, System.String[]
        A single string object or a list of string objects representing the webhooks's names.

    System.Collections.ArrayList
        List of webhooks from 'Get-HPEGLWebhook'.

    .OUTPUTS
    System.Collections.ArrayList
        A custom status object or array of objects containing the following PsCustomObject keys:  
        * Name - The name of the webhook used for the endpoint verification.
        * Status - The status of the verification attempt (Failed for HTTP error return; Complete if successful; Warning if no action is needed). 
        * Details - Additional information about the status. 
        * Exception - Information about any exceptions generated during the operation.
    
   #>

    [CmdletBinding()]
    Param( 
        
        [Parameter (Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [String]$Name,

        [Switch]$WhatIf
    ) 

    Begin {

        $Caller = (Get-PSCallStack)[1].Command

        "[{0}] Called from: '{1}'" -f $MyInvocation.InvocationName.ToString().ToUpper(), $Caller | Write-Verbose

        $ConfirmEndpointStatus = [System.Collections.ArrayList]::new()

    }

    Process {

        "[{0}] Bound PS Parameters: `n{1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), ($PSBoundParameters | out-string) | Write-Verbose

        # Build object for the output
        $objStatus = [pscustomobject]@{
  
            Name      = $Name
            Status    = $Null
            Details   = $Null
            Exception = $Null
        }

        try {
            $WebhookResource = Get-HPEGLWebhook -Name $Name
            $WebhookID = $WebhookResource.id
        }
        catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }

        if (-not $WebhookID) {

            "[{0}] Webhook '{1}' cannot be found in the workspace." -f $MyInvocation.InvocationName.ToString().ToUpper(), $Name | Write-Verbose

            if ($WhatIf) {
                $ErrorMessage = "Webhook '{0}' cannot be found in the workspace!" -f $Name
                Write-Warning "$ErrorMessage Cannot display API request."
                return
            }
            else {
                $objStatus.Status = "Warning"
                $objStatus.Details = "Webhook cannot be found in the workspace!"
            }
        }
        else {

            "[{0}] Webhook '{1}' found with ID: '{2}'. Verifying endpoint." -f $MyInvocation.InvocationName.ToString().ToUpper(), $Name, $WebhookID | Write-Verbose

            $Uri = (Get-GLWebhooksUri) + "/" + $WebhookID + "/verify"

            try {
                $Response = Invoke-HPEGLWebRequest -Uri $Uri -method POST -WhatIfBoolean $WhatIf -Verbose:$VerbosePreference    

                if (-not $WhatIf) {

                    "[{0}] Webhook endpoint verification raw response: `n{1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), $Response | Write-Verbose

                    "[{0}] Webhook '{1}' endpoint verified successfully." -f $MyInvocation.InvocationName.ToString().ToUpper(), $Name | Write-Verbose

                    $objStatus.Status = "Complete"
                    $objStatus.Details = "Webhook endpoint verified successfully."

                }
            }
            catch {
                if (-not $WhatIf) {
                    $objStatus.Status = "Failed"
                    $objStatus.Details = if ($_.Exception.Message) { $_.Exception.Message } else { "Webhook endpoint verification failed!" }
                    $objStatus.Exception = $Global:HPECOMInvokeReturnData 
                }
            }           
        }

        if (-not $WhatIf) { [void] $ConfirmEndpointStatus.add($objStatus) }

    }

    end {

        if ($ConfirmEndpointStatus.Count -gt 0) {

            $ConfirmEndpointStatus = Invoke-RepackageObjectWithType -RawObject $ConfirmEndpointStatus -ObjectName "GL.objStatus.NSDE"    
            Return $ConfirmEndpointStatus
        }

    }
}

Function Invoke-HPEGLWebhookDeliveryRetry {
    <#
    .SYNOPSIS
    Retries a failed webhook delivery.

    .DESCRIPTION
    This Cmdlet submits a retry request for a specific failed webhook delivery.
    
    Use 'Get-HPEGLWebhook -Name <name> -ShowRecentDeliveries' to list recent deliveries and identify
    failures eligible for retry (those with 'RetryStatus' set to 'RETRY'). The 'FailureId' of a
    retryable delivery can then be passed directly or through the pipeline to this cmdlet.

    .PARAMETER Name
    The name of the webhook that owns the delivery failure.

    .PARAMETER FailureId
    The unique identifier of the delivery failure to retry. This is the 'failureId' property
    of a delivery object returned by 'Get-HPEGLWebhook -ShowRecentDeliveries'.

    .PARAMETER WhatIf
    Shows the raw REST API call that would be made to HPE GreenLake instead of sending the request. This option is useful for understanding the inner workings of the native REST API calls used by the cmdlet.

    .EXAMPLE
    Invoke-HPEGLWebhookDeliveryRetry -Name "Webhook for audit log events" -FailureId "a4831e24-c536-4719-88ca-2afe5a959237"

    Retries the specified delivery failure for the webhook named 'Webhook for audit log events'.

    .EXAMPLE
    Get-HPEGLWebhook -Name "Webhook for audit log events" -ShowRecentDeliveries | Where-Object { $_.retryStatus -eq "RETRY" } | Invoke-HPEGLWebhookDeliveryRetry

    Retries all eligible failed deliveries for the webhook named 'Webhook for audit log events'.

    .EXAMPLE
    Get-HPEGLWebhook -Name "Webhook for audit log events" -ShowRecentDeliveries | Where-Object { $_.retryStatus -eq "RETRY" } | Invoke-HPEGLWebhookDeliveryRetry -WhatIf

    Shows the REST API calls that would be made to retry all eligible failed deliveries without actually submitting them.

    .INPUTS
    System.Collections.ArrayList
        List of recent webhook deliveries from 'Get-HPEGLWebhook -ShowRecentDeliveries'.

    .OUTPUTS
    System.Collections.ArrayList
        A custom status object or array of objects containing the following PsCustomObject keys:  
        * Name - The name of the webhook.
        * Status - The status of the retry attempt (Failed for HTTP error return; Complete if successful; Warning if no action is needed). 
        * Details - Additional information about the status. 
        * Exception - Information about any exceptions generated during the operation.
    
   #>

    [CmdletBinding()]
    Param( 
        
        [Parameter (Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias("webhookName")]
        [ValidateNotNullOrEmpty()]
        [String]$Name,

        [Parameter (ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [String]$FailureId,

        [Switch]$WhatIf
    ) 

    Begin {

        $Caller = (Get-PSCallStack)[1].Command

        "[{0}] Called from: '{1}'" -f $MyInvocation.InvocationName.ToString().ToUpper(), $Caller | Write-Verbose

        $DeliveryRetryStatus = [System.Collections.ArrayList]::new()

    }

    Process {

        "[{0}] Bound PS Parameters: `n{1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), ($PSBoundParameters | out-string) | Write-Verbose

        # Build object for the output
        $objStatus = [pscustomobject]@{
  
            Name      = $Name
            Status    = $Null
            Details   = $Null
            Exception = $Null
        }

        if (-not $FailureId) {

            "[{0}] No FailureId provided for webhook '{1}'." -f $MyInvocation.InvocationName.ToString().ToUpper(), $Name | Write-Verbose

            if ($WhatIf) {
                $ErrorMessage = "No failure ID provided for webhook '{0}'!" -f $Name
                Write-Warning "$ErrorMessage Cannot display API request."
                return
            }
            else {
                $objStatus.Status = "Warning"
                $objStatus.Details = "No failure ID provided. Delivery cannot be retried."
            }
        }
        else {

            try {
                $WebhookResource = Get-HPEGLWebhook -Name $Name
                $WebhookID = $WebhookResource.id
            }
            catch {
                $PSCmdlet.ThrowTerminatingError($_)
            }

            if (-not $WebhookID) {

                "[{0}] Webhook '{1}' cannot be found in the workspace." -f $MyInvocation.InvocationName.ToString().ToUpper(), $Name | Write-Verbose

                if ($WhatIf) {
                    $ErrorMessage = "Webhook '{0}' cannot be found in the workspace!" -f $Name
                    Write-Warning "$ErrorMessage Cannot display API request."
                    return
                }
                else {
                    $objStatus.Status = "Warning"
                    $objStatus.Details = "Webhook cannot be found in the workspace!"
                }
            }
            else {

                "[{0}] Webhook '{1}' found with ID: '{2}'. Retrying delivery failure '{3}'." -f $MyInvocation.InvocationName.ToString().ToUpper(), $Name, $WebhookID, $FailureId | Write-Verbose

                $Uri = (Get-GLWebhooksUri) + "/" + $WebhookID + "/delivery-failures/" + $FailureId + "/retry"

                try {
                    $Response = Invoke-HPEGLWebRequest -Uri $Uri -method POST -WhatIfBoolean $WhatIf -Verbose:$VerbosePreference    

                    if (-not $WhatIf) {

                        "[{0}] Delivery retry raw response: `n{1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), $Response | Write-Verbose

                        "[{0}] Delivery failure '{1}' retry successfully submitted for webhook '{2}'." -f $MyInvocation.InvocationName.ToString().ToUpper(), $FailureId, $Name | Write-Verbose

                        $objStatus.Status = "Complete"
                        $objStatus.Details = "Delivery retry for failure ID '{0}' successfully submitted." -f $FailureId

                    }
                }
                catch {
                    if (-not $WhatIf) {
                        $objStatus.Status = "Failed"
                        $objStatus.Details = if ($_.Exception.Message) { $_.Exception.Message } else { "Delivery retry failed!" }
                        $objStatus.Exception = $Global:HPECOMInvokeReturnData 
                    }
                }           

            }

        }

        if (-not $WhatIf) { [void] $DeliveryRetryStatus.add($objStatus) }

    }

    end {

        if ($DeliveryRetryStatus.Count -gt 0) {

            $DeliveryRetryStatus = Invoke-RepackageObjectWithType -RawObject $DeliveryRetryStatus -ObjectName "GL.objStatus.NSDE"    
            Return $DeliveryRetryStatus
        }

    }
}

# Private functions (not exported)
function Invoke-RestMethodWhatIf {   
    Param   (   
        $Uri,
        $Method,
        $Headers,
        $Websession,
        $ContentType,
        $Body,
        [ValidateSet ('Invoke-HPEGLWebRequest', 'Invoke-HPEGLWebRequest', 'Invoke-RestMethod', 'Invoke-WebRequest')]
        $Cmdlet
    )
    process {
        if ( -not $Body ) {
            $Body = 'No Body provided'
        }
        Write-Warning "You have selected the '-WhatIf' option; therefore, the call will not be made. Instead, you will see a preview of the REST API call."
        Write-host "The cmdlet executed for this call will be:" 
        write-host  "$Cmdlet" -ForegroundColor green
        Write-host "The URI for this call will be:" 
        write-host  "$Uri" -ForegroundColor green
        Write-host "The Method of this call will be:"
        write-host -ForegroundColor green $Method

        if ($headers) {
            Write-host "The Header for this call will be:"
            $headerString = ($Headers | ConvertTo-Json) -Replace 'Bearer \S+', 'Bearer [REDACTED]' | Out-String
            $headerString = $headerString.TrimEnd("`r", "`n")
            Write-host -ForegroundColor green $headerString
        }
        if ($websession) {
            Write-host "The Websession for this call will be:"
            $websessionString = ($websession.headers | ConvertTo-Json) -Replace 'Bearer \S+', 'Bearer [REDACTED]' | Out-String
            $websessionString = $websessionString.TrimEnd("`r", "`n")
            write-host -ForegroundColor green $websessionString
        }
        if ( $ContentType ) {
            write-host "The Content-Type is set to:"
            write-host -ForegroundColor green $ContentType
        }  
        if ( $Body ) {
            write-host "The Body of this call will be:"
            write-host -foregroundcolor green ($Body -Replace '"access_token"\s*:\s*"[^"]+"', '"access_token": "[REDACTED]"' | Out-String)
        }
    }
}

function Invoke-RepackageObjectWithType {
    Param (
        $RawObject,
        $ObjectName,
        [boolean]   $WhatIf = $false
    )
    process {
        if ( $RawObject ) {
            $OutputObject = @()
            if ( $WhatIf ) {
                Return 
            }
            foreach ( $RawElementObject in $RawObject ) {

                # "[{0}] Element: `n{1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), ($RawElementObject | out-string) | write-verbose

                $DataSetType = "HPEGreenLake.$ObjectName"
                $RawElementObject.PSTypeNames.Insert(0, $DataSetType)
                # "[{0}] Element PSTypeName set: `n{1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), ($RawElementObject.PSTypeNames[0] | out-string)| write-verbose
                # "[{0}] Element PSObject TypeNames set: `n{1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), ($RawElementObject.PSObject.TypeNames[0] | out-string)| write-verbose
                
                $RawElementObject.PSObject.TypeNames.Insert(0, $DataSetType)
                # "[{0}] Element PSObject TypeNames set: `n{1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), ($RawElementObject.PSObject.TypeNames[0] | out-string)| write-verbose

                $OutputObject += $RawElementObject
            }

            # "[{0}] Object typenames : `n{1}" -f $MyInvocation.InvocationName.ToString().ToUpper(), ($OutputObject.PSObject.TypeNames | Out-String) | write-verbose

            if ($OutputObject.PSObject.TypeNames -notcontains $DataSetType) {

                # "[{0}] Object typenames added using Add-Member as the object is read only" -f $MyInvocation.InvocationName.ToString().ToUpper() | write-verbose

                foreach ($item in $OutputObject) {
                    [void]($item | Add-Member -MemberType NoteProperty -Name PSObject.TypeNames -Value @( $DataSetType) -Force)
                }
            }

            return $OutputObject
        }
        else {
 
            # "[{0}] Null value sent to create object type." -f $MyInvocation.InvocationName.ToString().ToUpper() | Write-Verbose
            
            return
        }
    }   
}


# Export only public functions and aliases
Export-ModuleMember -Function 'Get-HPEGLWebhook', 'New-HPEGLWebhook', 'Set-HPEGLWebhook', 'Send-HPEGLWebhookTest', 'Remove-HPEGLWebhook', 'Get-HPEGLWebhookSubscription', 'Add-HPEGLWebhookSubscription', 'Remove-HPEGLWebhookSubscription', 'Confirm-HPEGLWebhookEndpoint', 'Invoke-HPEGLWebhookDeliveryRetry' -Alias *



# SIG # Begin signature block
# MIIqPwYJKoZIhvcNAQcCoIIqMDCCKiwCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCCGnOtBDZosQ4n2
# ksiqAKzsH4R5Hl+YOPBqG9GvIudCD6CCDIMwggYaMIIEAqADAgECAhBiHW0MUgGe
# O5B5FSCJIRwKMA0GCSqGSIb3DQEBDAUAMFYxCzAJBgNVBAYTAkdCMRgwFgYDVQQK
# Ew9TZWN0aWdvIExpbWl0ZWQxLTArBgNVBAMTJFNlY3RpZ28gUHVibGljIENvZGUg
# U2lnbmluZyBSb290IFI0NjAeFw0yMTAzMjIwMDAwMDBaFw0zNjAzMjEyMzU5NTla
# MFQxCzAJBgNVBAYTAkdCMRgwFgYDVQQKEw9TZWN0aWdvIExpbWl0ZWQxKzApBgNV
# BAMTIlNlY3RpZ28gUHVibGljIENvZGUgU2lnbmluZyBDQSBSMzYwggGiMA0GCSqG
# SIb3DQEBAQUAA4IBjwAwggGKAoIBgQCbK51T+jU/jmAGQ2rAz/V/9shTUxjIztNs
# fvxYB5UXeWUzCxEeAEZGbEN4QMgCsJLZUKhWThj/yPqy0iSZhXkZ6Pg2A2NVDgFi
# gOMYzB2OKhdqfWGVoYW3haT29PSTahYkwmMv0b/83nbeECbiMXhSOtbam+/36F09
# fy1tsB8je/RV0mIk8XL/tfCK6cPuYHE215wzrK0h1SWHTxPbPuYkRdkP05ZwmRmT
# nAO5/arnY83jeNzhP06ShdnRqtZlV59+8yv+KIhE5ILMqgOZYAENHNX9SJDm+qxp
# 4VqpB3MV/h53yl41aHU5pledi9lCBbH9JeIkNFICiVHNkRmq4TpxtwfvjsUedyz8
# rNyfQJy/aOs5b4s+ac7IH60B+Ja7TVM+EKv1WuTGwcLmoU3FpOFMbmPj8pz44MPZ
# 1f9+YEQIQty/NQd/2yGgW+ufflcZ/ZE9o1M7a5Jnqf2i2/uMSWymR8r2oQBMdlyh
# 2n5HirY4jKnFH/9gRvd+QOfdRrJZb1sCAwEAAaOCAWQwggFgMB8GA1UdIwQYMBaA
# FDLrkpr/NZZILyhAQnAgNpFcF4XmMB0GA1UdDgQWBBQPKssghyi47G9IritUpimq
# F6TNDDAOBgNVHQ8BAf8EBAMCAYYwEgYDVR0TAQH/BAgwBgEB/wIBADATBgNVHSUE
# DDAKBggrBgEFBQcDAzAbBgNVHSAEFDASMAYGBFUdIAAwCAYGZ4EMAQQBMEsGA1Ud
# HwREMEIwQKA+oDyGOmh0dHA6Ly9jcmwuc2VjdGlnby5jb20vU2VjdGlnb1B1Ymxp
# Y0NvZGVTaWduaW5nUm9vdFI0Ni5jcmwwewYIKwYBBQUHAQEEbzBtMEYGCCsGAQUF
# BzAChjpodHRwOi8vY3J0LnNlY3RpZ28uY29tL1NlY3RpZ29QdWJsaWNDb2RlU2ln
# bmluZ1Jvb3RSNDYucDdjMCMGCCsGAQUFBzABhhdodHRwOi8vb2NzcC5zZWN0aWdv
# LmNvbTANBgkqhkiG9w0BAQwFAAOCAgEABv+C4XdjNm57oRUgmxP/BP6YdURhw1aV
# cdGRP4Wh60BAscjW4HL9hcpkOTz5jUug2oeunbYAowbFC2AKK+cMcXIBD0ZdOaWT
# syNyBBsMLHqafvIhrCymlaS98+QpoBCyKppP0OcxYEdU0hpsaqBBIZOtBajjcw5+
# w/KeFvPYfLF/ldYpmlG+vd0xqlqd099iChnyIMvY5HexjO2AmtsbpVn0OhNcWbWD
# RF/3sBp6fWXhz7DcML4iTAWS+MVXeNLj1lJziVKEoroGs9Mlizg0bUMbOalOhOfC
# ipnx8CaLZeVme5yELg09Jlo8BMe80jO37PU8ejfkP9/uPak7VLwELKxAMcJszkye
# iaerlphwoKx1uHRzNyE6bxuSKcutisqmKL5OTunAvtONEoteSiabkPVSZ2z76mKn
# zAfZxCl/3dq3dUNw4rg3sTCggkHSRqTqlLMS7gjrhTqBmzu1L90Y1KWN/Y5JKdGv
# spbOrTfOXyXvmPL6E52z1NZJ6ctuMFBQZH3pwWvqURR8AgQdULUvrxjUYbHHj95E
# jza63zdrEcxWLDX6xWls/GDnVNueKjWUH3fTv1Y8Wdho698YADR7TNx8X8z2Bev6
# SivBBOHY+uqiirZtg0y9ShQoPzmCcn63Syatatvx157YK9hlcPmVoa1oDE5/L9Uo
# 2bC5a4CH2RwwggZhMIIEyaADAgECAhEAyDHh+zCQwUNyJV9S6gqqvTANBgkqhkiG
# 9w0BAQwFADBUMQswCQYDVQQGEwJHQjEYMBYGA1UEChMPU2VjdGlnbyBMaW1pdGVk
# MSswKQYDVQQDEyJTZWN0aWdvIFB1YmxpYyBDb2RlIFNpZ25pbmcgQ0EgUjM2MB4X
# DTI1MDUyMDAwMDAwMFoXDTI4MDUxOTIzNTk1OVowdzELMAkGA1UEBhMCVVMxDjAM
# BgNVBAgMBVRleGFzMSswKQYDVQQKDCJIZXdsZXR0IFBhY2thcmQgRW50ZXJwcmlz
# ZSBDb21wYW55MSswKQYDVQQDDCJIZXdsZXR0IFBhY2thcmQgRW50ZXJwcmlzZSBD
# b21wYW55MIICIjANBgkqhkiG9w0BAQEFAAOCAg8AMIICCgKCAgEA37AD03qwcmuC
# QyxRB2VBM7SfUf0SmpQb8iaPvGmxw5uoDBY3gdC/3Xq/rfM3ndCn03hNdGyucpC7
# tD4zmel6yYqxyXDVr45Jd2cz9jFXoYTOMcuDV6I6CvU/EnbFxWhv0VCp+2Ipz4+u
# JGI6aVlMpFpLbgPjhp9ogd/89HEyi1FkSFoarnvxxaXm93S81k7FD/4EdtvumuGI
# 4V8p39GfbCiMuHku8BzSQ2g86gWFnOaVhY6h4XWvEmE8LPYkU/STrej28FlgkSt9
# f/Jg6+dvRKm92uN2Z760Eql9+DTWkGmGe4YrIyD25XDa07sS9tIpVWzLrGOyecaV
# pJwVVBqCadXDgkgTYKw/UlS+cEqsviT6wREGl4aX/GbeNO6Y4oDTTYkabW3peg1k
# u0v90oDqzoTaWEE5ly2UajvXIgzpFLLXqpR6GYkv/y3ZJV0chBqRtAObebH7XOBa
# 5a2kqMBw0gkIZBJHd8+PCPH/U7eJkeKXtGGj2uTudcGjZgOjVcFYdCRnufJdisrV
# 7bj0Hzghcv3QyRXL3rRjcNb4ccKNnSgF/8cmiTVpvFHTfUKsYdkbM6wsbjXRdJNA
# DjGOYRms7tKsii3/oXO+2S1Um7yomBZQ2+wVRCY6MrRX1onDKid5t5AyWFtRu0aQ
# cdBmHG6JeDiQ3Hrb2g9kZhuFkgABVBkCAwEAAaOCAYkwggGFMB8GA1UdIwQYMBaA
# FA8qyyCHKLjsb0iuK1SmKaoXpM0MMB0GA1UdDgQWBBQH4rUE0gsy8LW2G3vmoYtO
# nZ8zEjAOBgNVHQ8BAf8EBAMCB4AwDAYDVR0TAQH/BAIwADATBgNVHSUEDDAKBggr
# BgEFBQcDAzBKBgNVHSAEQzBBMDUGDCsGAQQBsjEBAgEDAjAlMCMGCCsGAQUFBwIB
# FhdodHRwczovL3NlY3RpZ28uY29tL0NQUzAIBgZngQwBBAEwSQYDVR0fBEIwQDA+
# oDygOoY4aHR0cDovL2NybC5zZWN0aWdvLmNvbS9TZWN0aWdvUHVibGljQ29kZVNp
# Z25pbmdDQVIzNi5jcmwweQYIKwYBBQUHAQEEbTBrMEQGCCsGAQUFBzAChjhodHRw
# Oi8vY3J0LnNlY3RpZ28uY29tL1NlY3RpZ29QdWJsaWNDb2RlU2lnbmluZ0NBUjM2
# LmNydDAjBggrBgEFBQcwAYYXaHR0cDovL29jc3Auc2VjdGlnby5jb20wDQYJKoZI
# hvcNAQEMBQADggGBAIax+Yaj5EciDlztft4iAfD2CtIWEF0cxR+UbbvJEs865wyo
# O3ZQoujr0FJ+P5fjDKLbamHrEWmyoD2YC4lzecmnFOnY0y4uJ9zBY8B6X6TU9e6+
# TfZtlXd44YffXYAfoLX+uYjVJcZOaMuXF61+CFpjLJjepsD8m1gdj5QUz2sH6GOf
# U6mEm8SHvKpgPMV/yhEKqgjlenY6Ao49RkxnDuvRlMP8SFPB+8bxiLegEdGaei8n
# Sr/j5YeDZFevUJ696T4W45QGrwAhBBpbKDz6CzlImC1b2C8Bp02XBAsOQs/uCIaQ
# v5XxUmVxmb85tDJkd7QfqHo2z1T2NYMkvXUcSClYRuVxxC/frpqcrxS9O9xEv65B
# oUztAJSXsTdfpUjWeNOnhq8lrwa2XAD3fbagNF6ElsBiNDSbwHCG/iY4kAyaVpbA
# Ytaa6TfzdI/I0EaCX5xYRW56ccI2AnbaEVKz9gVjzi8hBLALlRhrs1uMFtPjnZ+o
# A+rbZZyGZkz3xbUYKTGCHRIwgh0OAgEBMGkwVDELMAkGA1UEBhMCR0IxGDAWBgNV
# BAoTD1NlY3RpZ28gTGltaXRlZDErMCkGA1UEAxMiU2VjdGlnbyBQdWJsaWMgQ29k
# ZSBTaWduaW5nIENBIFIzNgIRAMgx4fswkMFDciVfUuoKqr0wDQYJYIZIAWUDBAIB
# BQCgfDAQBgorBgEEAYI3AgEMMQIwADAZBgkqhkiG9w0BCQMxDAYKKwYBBAGCNwIB
# BDAcBgorBgEEAYI3AgELMQ4wDAYKKwYBBAGCNwIBFTAvBgkqhkiG9w0BCQQxIgQg
# v7cUATJPMATjUAweNppkmRxDRgSXqKeHznVTCNLVLnwwDQYJKoZIhvcNAQEBBQAE
# ggIAWBUfZeHCGrqCczi3LSPqs2aL4HWPoF18bLaTjS2yasU8Mmb47Z7TdtHshDAs
# rSWUMgZicaP8IkFqwTOseYX/MaB2Lp0fj9ucgm4BPoUTknJUWXgpLYDMoXkhut8M
# DirCxDn0BulzKD1QeNkBOmSUC2JyXq6dbEn3VVEMHlZxIn8MJSmew3oUUouiCHOz
# E4ma7wVcAdA3/SE3Xz/eYE9UnpgfLrHf7nyTH/+R75txhbOnqUqMfuwjy7ELRe7T
# js8oxIwLvaPhf9JlqJAhMjIQrjTSV5yvPT1crCmIGMtK8jbvM404U4m1Y4SgK6iC
# Fc07qDO5A+AfrW1CIRa+N8rMW+AwjXFEmdaJ/C6YZJZeVAwf8kL9rK5T3n0eZu9A
# 9GCzN3z8+ZfHg6A6+rMlkwuChdU4MZTarRHmIDENGgLTy0mTpdlrUr3AJ61cmNkn
# cJCzLsPSbN5hXbsLT7jYIaNp2kJq4tnQvSfza+a2F0pNEaDxRackF+Qaxp96TNn4
# 6I/2mWAAi2KlCDHBgUKUAQm1ZZMf/3wCsd1hKQJpl4DQ1k2jeJnCOwvnIbaxdwCk
# Y0OsOcbmzY5Yg2iL8s8EtxargHgTuLBa/f2/0MXNwO1VXWtdYeBebLLuTGDrzwxL
# 9PKmGVyu7UwNOqyTO6Uub9nsX0b7MaQ0p/9JAr9LlJKvyxKhghn8MIIZ+AYKKwYB
# BAGCNwMDATGCGegwghnkBgkqhkiG9w0BBwKgghnVMIIZ0QIBAzEPMA0GCWCGSAFl
# AwQCAgUAMIIBBwYLKoZIhvcNAQkQAQSggfcEgfQwgfECAQEGCisGAQQBsjECAQEw
# QTANBglghkgBZQMEAgIFAAQw7FiHV8c0WzqF58Wwnp4fJg9hk0qnHCSl+jVKMSvw
# pr0fQ31a97v6z25j2re49GU2AhQ2PwkUJTr1pchHQWzF6y/j5TsrlRgPMjAyNjEy
# MjExNDIyNTJaoHakdDByMQswCQYDVQQGEwJHQjEXMBUGA1UECBMOR3JlYXRlciBM
# b25kb24xGDAWBgNVBAoTD1NlY3RpZ28gTGltaXRlZDEwMC4GA1UEAxMnU2VjdGln
# byBQdWJsaWMgVGltZSBTdGFtcGluZyBTaWduZXIgUjM3oIIUFzCCBuIwggTKoAMC
# AQICEQDnTvJVsFBP+tum3/f8i6MVMA0GCSqGSIb3DQEBDAUAMFUxCzAJBgNVBAYT
# AkdCMRgwFgYDVQQKEw9TZWN0aWdvIExpbWl0ZWQxLDAqBgNVBAMTI1NlY3RpZ28g
# UHVibGljIFRpbWUgU3RhbXBpbmcgQ0EgUjQxMB4XDTI2MDMyNTAwMDAwMFoXDTM3
# MDYyNDIzNTk1OVowcjELMAkGA1UEBhMCR0IxFzAVBgNVBAgTDkdyZWF0ZXIgTG9u
# ZG9uMRgwFgYDVQQKEw9TZWN0aWdvIExpbWl0ZWQxMDAuBgNVBAMTJ1NlY3RpZ28g
# UHVibGljIFRpbWUgU3RhbXBpbmcgU2lnbmVyIFIzNzCCAiIwDQYJKoZIhvcNAQEB
# BQADggIPADCCAgoCggIBALL/w21L3FDZRS0FEXfZuPtUrefibnRSqOT/NNyJLOJh
# XjQfUspqHT+gSSVgbjYThUI/cO+wFQHoOakKQNnSMKdkE8gR69ofXlkk5DAVY/Zl
# evliOUmlvrw2Vuz4SU28rHfb/Vgd17eqpRIvJuO6XE8vPpPzn4c4iorszUF6nwuy
# nKEQ/+rqfDmQbFNKsa+5+Z4f4kXwKdUFxUwUDjQWUhiHRwMlUWGF9N91aAvL+9a4
# sxCgqR/ez8W8HJ/XqvSu1vIeb+J6bDFKKgkv3PJkMMpQ0BsdeXR2FejZXFRXY1w9
# dZe6gqyMv7px+TpWbYMefECUV0WxoEMgXUk6RKcLo94uUHOdmfZu4Xe8ghglyro3
# /N4VEKTj8dcPPvOBGxFEx1QH6uHKTkWhloGPDScurcZnd8KUtTHl6zmlQDHM04Mw
# GfsmQViKnYEAYE8RHl5XRE6GTq0ZMb59SIyJX6+CODVic/kW+dhbIS1Z5AP8HaGn
# e/PRG+12QzSneKDJp3Ot+k4GrmmlWT9iy6FNCQ/32K+d4cAZ+Ll7uWbEn6Z6gE+t
# Eu7MyZvzWvPNsRKMkcyyflFW1zpRyzutwypALXc9Qg7sFsYERNXa58KZXqU9Onc/
# tck6+adQJFM9tW8xOnE//P5I4eDj84IGGKqzgUD37ihC+WST3DfY0YBKWL0Zaubn
# AgMBAAGjggGOMIIBijAfBgNVHSMEGDAWgBQ6dKUMZ8ZCUML9tfzHuyk0gvR6uTAd
# BgNVHQ4EFgQUYRDpehKvUcSF1PLPpHQPUM0gr/gwDgYDVR0PAQH/BAQDAgbAMAwG
# A1UdEwEB/wQCMAAwFgYDVR0lAQH/BAwwCgYIKwYBBQUHAwgwSgYDVR0gBEMwQTAI
# BgZngQwBBAIwNQYMKwYBBAGyMQECAQMIMCUwIwYIKwYBBQUHAgEWF2h0dHBzOi8v
# c2VjdGlnby5jb20vQ1BTMEoGA1UdHwRDMEEwP6A9oDuGOWh0dHA6Ly9jcmwuc2Vj
# dGlnby5jb20vU2VjdGlnb1B1YmxpY1RpbWVTdGFtcGluZ0NBUjQxLmNybDB6Bggr
# BgEFBQcBAQRuMGwwRQYIKwYBBQUHMAKGOWh0dHA6Ly9jcnQuc2VjdGlnby5jb20v
# U2VjdGlnb1B1YmxpY1RpbWVTdGFtcGluZ0NBUjQxLmNydDAjBggrBgEFBQcwAYYX
# aHR0cDovL29jc3Auc2VjdGlnby5jb20wDQYJKoZIhvcNAQEMBQADggIBAAPqPY3R
# rM36GXqTpsoHn9TpW5I6z3dkFvc9zPL1W0Egq7j3jtnkbAvRoWeAjGX4ZK4sWsmA
# +u4EJG8okQmybuS/4tDUI5UIQb21n4hG2vihxShrneWB0VoQ2VLQ3jCCRmRtAQ+/
# 7H7WVKNiH5Pgl4v2ZTOdPsStzpKnl1YuRrmww/+bcZmLqgk909ywIpZqAfubYfbE
# MYjIckLk90f2mG+L8qaGSS2JJVM02pV5XltZ1fbOFETpRN/PQhwygIv33qUUjJ1f
# E4ITgw0McMzRqziWdOJP8ocxxw7qXxz1OdRWCalyL1qvUgAFnZTVdSRiMYZKf0wL
# cQcM/1Xf1W4FW9nff8ERX8RZJGt/TtPuMWmUpf6BCv9Q6o8YyUTtknvZRpSQ0nLt
# tWXdtwsrN2mMgfMuR//gxVrVXvDzCoK/lbiA6dEZOW53lQwBFtEzwE/FH8Jdhegy
# Yg4PymZOTZrGBEvgsbxe25yEhJ0IdGa1pwCYsarldJhJVMdNcAOU7jyIMqHcczav
# 3wtIXp/SwbXZ3xX0mfsLfANSJ47G4qPgx1atb6GIlTaQXzu/p4fTQeAIUVzZXT4K
# 984IyfuO7NLjWMtog1wGUpZD98pv+4Mt9Y5bvfPUjaUVjtePy1DVdi0rl5ESNYi0
# zyOmXVxtA5zzxu1H7RdLZOZugT/XjX69rY9bMIIGpzCCBI+gAwIBAgIRAJCsCHIg
# /cWnxGtcxw33PQYwDQYJKoZIhvcNAQEMBQAwVzELMAkGA1UEBhMCR0IxGDAWBgNV
# BAoTD1NlY3RpZ28gTGltaXRlZDEuMCwGA1UEAxMlU2VjdGlnbyBQdWJsaWMgVGlt
# ZSBTdGFtcGluZyBSb290IFI0NjAeFw0yNjAzMjUwMDAwMDBaFw00MTAzMjQyMzU5
# NTlaMFUxCzAJBgNVBAYTAkdCMRgwFgYDVQQKEw9TZWN0aWdvIExpbWl0ZWQxLDAq
# BgNVBAMTI1NlY3RpZ28gUHVibGljIFRpbWUgU3RhbXBpbmcgQ0EgUjQxMIICIjAN
# BgkqhkiG9w0BAQEFAAOCAg8AMIICCgKCAgEAruRKogGtghxi+WYtW5oDzPDVF8GG
# SfgbUKh6bONxi0wvrI1S8qbAYfvLr/ky5ILVRg//70pgNKq8xC3/WEQodjEwAP2h
# mkGShoNAUQps4kd6Wwp74Fo7RlwQ1Mp949ytpWQDvCsYBbZccDmBAJC/ggqiuL/c
# 805fGcMw6TzIgyBWuUx5PGp9YnheSNPXFzaz0MPtREdZYk4WhtM+hazqasMWVpj0
# WUAcNhN9vO/FAdWy9Gafdb7lmYLDKTTYjwqAY9P9RfixPPjUaJH6mnBSNBdrX7a0
# Qdlux0ApS0fc48RW1m+W3tq3HiHzch1FHyhiLzCNjc6MUpcV5xalBvPOw/FtQo/A
# xaJOvPCSsVrx0f/WkMpEm3fvVbrY9+oo9rIKv9ducE6VGfwIAtKYedG0bO4Ba1Mm
# lxPcErDqjLwggvrBJu73fwXpkhtE0hzV0psgm2vhQs3pHll9N00SHBdy2qndEcNu
# Dh+46XouM2hoXCO533YQQOHPEUnMTWOo3hyxx5kjDE5PVqp+x+HS4VAT+WBMG4Gz
# eLr9YvZbU5x5YvLdcR1dErV/QRYK55rp019fZFF2NR+TkSW0WcmQ3b5taGcrXg49
# EpzKM6/mEpnSJXg1E13X6GO29rWs/LNvkGzsS8XGoRCGBls6ruofeebSsHADR3Ge
# IE5gIU927bjokLECAwEAAaOCAW4wggFqMB8GA1UdIwQYMBaAFPZ3at0//QET/xah
# bIICL9AKPRQlMB0GA1UdDgQWBBQ6dKUMZ8ZCUML9tfzHuyk0gvR6uTAOBgNVHQ8B
# Af8EBAMCAYYwEgYDVR0TAQH/BAgwBgEB/wIBADATBgNVHSUEDDAKBggrBgEFBQcD
# CDAjBgNVHSAEHDAaMAgGBmeBDAEEAjAOBgwrBgEEAbIxAQIBAwgwTAYDVR0fBEUw
# QzBBoD+gPYY7aHR0cDovL2NybC5zZWN0aWdvLmNvbS9TZWN0aWdvUHVibGljVGlt
# ZVN0YW1waW5nUm9vdFI0Ni5jcmwwfAYIKwYBBQUHAQEEcDBuMEcGCCsGAQUFBzAC
# hjtodHRwOi8vY3J0LnNlY3RpZ28uY29tL1NlY3RpZ29QdWJsaWNUaW1lU3RhbXBp
# bmdSb290UjQ2LnA3YzAjBggrBgEFBQcwAYYXaHR0cDovL29jc3Auc2VjdGlnby5j
# b20wDQYJKoZIhvcNAQEMBQADggIBADLeUkdm8Z4DZvjfKHOhqu+hsdXNt+X5F+48
# PB6PTAJCRgA3qxxO3YbAV7baps4K/+2WWoWUspBkT4T2NXK49NvJAfCsztHSgtqk
# AQMLX4KjCypJF/+m2Ktrk993g+gcgKdv1yg9C3JmYdJCnnL0ga+pZ/Wo1+rtXZ8d
# nwO8RCstTN6gYX0ElFi7Y7NpxbdBC1S6bc05V/SA9HC/ojj33W6GdwnpU/iVylSk
# dkoHtHeGIhQLT2ZH0qPM9Wdce8v2fZsDCJQQJ8rll7OGLDbsXa2CLf0MRN9Twzif
# Q3rEuAXOx/TkzkZRFfwL34hf1XqSmaYq2tTMy2LgsPrqC2Z/6ZKb3fgrzU0vphB4
# wSTWulitY/KlxbvoyKvrBvUCCx4sgeqf8aR65CbvM5MN/d/lahfXipU2NlY0cXcn
# GS61XpmeGKd8It92/lufApZR9x6o5qMJWe0jq4JsfGMGDpIKx7FzkB8gaejuBUW/
# CJ9Phc40+xJRonvVewn4S9yJVRWeM47irGbR9YlN3xruM/yZzhk+rAm9AW06nv7o
# b6RQkAXR+cTxiAPy620FF41NrViYB4UyKpzfx7x8jh4ubTOMz954YIdqyeiqqtsb
# BwXjWLP0dfMUPA3iIPnPdBKGnodGJTdSlPAMmKJdyvTPqmOXs/LMnf+2Za0Z6FXs
# IB9z9aXLMIIGgjCCBGqgAwIBAgIQNsKwvXwbOuejs902y8l1aDANBgkqhkiG9w0B
# AQwFADCBiDELMAkGA1UEBhMCVVMxEzARBgNVBAgTCk5ldyBKZXJzZXkxFDASBgNV
# BAcTC0plcnNleSBDaXR5MR4wHAYDVQQKExVUaGUgVVNFUlRSVVNUIE5ldHdvcmsx
# LjAsBgNVBAMTJVVTRVJUcnVzdCBSU0EgQ2VydGlmaWNhdGlvbiBBdXRob3JpdHkw
# HhcNMjEwMzIyMDAwMDAwWhcNMzgwMTE4MjM1OTU5WjBXMQswCQYDVQQGEwJHQjEY
# MBYGA1UEChMPU2VjdGlnbyBMaW1pdGVkMS4wLAYDVQQDEyVTZWN0aWdvIFB1Ymxp
# YyBUaW1lIFN0YW1waW5nIFJvb3QgUjQ2MIICIjANBgkqhkiG9w0BAQEFAAOCAg8A
# MIICCgKCAgEAiJ3YuUVnnR3d6LkmgZpUVMB8SQWbzFoVD9mUEES0QUCBdxSZqdTk
# dizICFNeINCSJS+lV1ipnW5ihkQyC0cRLWXUJzodqpnMRs46npiJPHrfLBOifjfh
# pdXJ2aHHsPHggGsCi7uE0awqKggE/LkYw3sqaBia67h/3awoqNvGqiFRJ+OTWYmU
# CO2GAXsePHi+/JUNAax3kpqstbl3vcTdOGhtKShvZIvjwulRH87rbukNyHGWX5tN
# K/WABKf+Gnoi4cmisS7oSimgHUI0Wn/4elNd40BFdSZ1EwpuddZ+Wr7+Dfo0lcHf
# lm/FDDrOJ3rWqauUP8hsokDoI7D/yUVI9DAE/WK3Jl3C4LKwIpn1mNzMyptRwsXK
# rop06m7NUNHdlTDEMovXAIDGAvYynPt5lutv8lZeI5w3MOlCybAZDpK3Dy1MKo+6
# aEtE9vtiTMzz/o2dYfdP0KWZwZIXbYsTIlg1YIetCpi5s14qiXOpRsKqFKqav9R1
# R5vj3NgevsAsvxsAnI8Oa5s2oy25qhsoBIGo/zi6GpxFj+mOdh35Xn91y72J4RGO
# JEoqzEIbW3q0b2iPuWLA911cRxgY5SJYubvjay3nSMbBPPFsyl6mY4/WYucmyS9l
# o3l7jk27MAe145GWxK4O3m3gEFEIkv7kRmefDR7Oe2T1HxAnICQvr9sCAwEAAaOC
# ARYwggESMB8GA1UdIwQYMBaAFFN5v1qqK0rPVIDh2JvAnfKyA2bLMB0GA1UdDgQW
# BBT2d2rdP/0BE/8WoWyCAi/QCj0UJTAOBgNVHQ8BAf8EBAMCAYYwDwYDVR0TAQH/
# BAUwAwEB/zATBgNVHSUEDDAKBggrBgEFBQcDCDARBgNVHSAECjAIMAYGBFUdIAAw
# UAYDVR0fBEkwRzBFoEOgQYY/aHR0cDovL2NybC51c2VydHJ1c3QuY29tL1VTRVJU
# cnVzdFJTQUNlcnRpZmljYXRpb25BdXRob3JpdHkuY3JsMDUGCCsGAQUFBwEBBCkw
# JzAlBggrBgEFBQcwAYYZaHR0cDovL29jc3AudXNlcnRydXN0LmNvbTANBgkqhkiG
# 9w0BAQwFAAOCAgEADr5lQe1oRLjlocXUEYfktzsljOt+2sgXke3Y8UPEooU5y39r
# AARaAdAxUeiX1ktLJ3+lgxtoLQhn5cFb3GF2SSZRX8ptQ6IvuD3wz/LNHKpQ5nX8
# hjsDLRhsyeIiJsms9yAWnvdYOdEMq1W61KE9JlBkB20XBee6JaXx4UBErc+YuoSb
# 1SxVf7nkNtUjPfcxuFtrQdRMRi/fInV/AobE8Gw/8yBMQKKaHt5eia8ybT8Y/Ffa
# 6HAJyz9gvEOcF1VWXG8OMeM7Vy7Bs6mSIkYeYtddU1ux1dQLbEGur18ut97wgGwD
# iGinCwKPyFO7ApcmVJOtlw9FVJxw/mL1TbyBns4zOgkaXFnnfzg4qbSvnrwyj1Ni
# urMp4pmAWjR+Pb/SIduPnmFzbSN/G8reZCL4fvGlvPFk4Uab/JVCSmj59+/mB2Gn
# 6G/UYOy8k60mKcmaAZsEVkhOFuoj4we8CYyaR9vd9PGZKSinaZIkvVjbH/3nlLb0
# a7SBIkiRzfPfS9T+JesylbHa1LtRV9U/7m0q7Ma2CQ/t392ioOssXW7oKLdOmMBl
# 14suVFBmbzrt5V5cQPnwtd3UOTpS9oCG+ZZheiIvPgkDmA8FzPsnfXW5qHELB43E
# T7HHFHeRPRYrMBKjkb8/IN7Po0d0hQoF4TeMM+zYAJzoKQnVKOLg8pZVPT8xggST
# MIIEjwIBATBqMFUxCzAJBgNVBAYTAkdCMRgwFgYDVQQKEw9TZWN0aWdvIExpbWl0
# ZWQxLDAqBgNVBAMTI1NlY3RpZ28gUHVibGljIFRpbWUgU3RhbXBpbmcgQ0EgUjQx
# AhEA507yVbBQT/rbpt/3/IujFTANBglghkgBZQMEAgIFAKCCAfowGgYJKoZIhvcN
# AQkDMQ0GCyqGSIb3DQEJEAEEMBwGCSqGSIb3DQEJBTEPFw0yNjEyMjExNDIyNTJa
# MD8GCSqGSIb3DQEJBDEyBDCnlNBCLYqbV7oorcSDJ1oryZUBLmhbyoIZ2ScjT2c5
# cF7Zuz8k3hAnL8NJTpfPAMAwggF7BgsqhkiG9w0BCRACDDGCAWowggFmMIIBYjAW
# BBTpeBipKNoVCp/hv5zMequ5oA7urDCBiAQUZcMoaW99TlAs/QPHwgaXGMr7908w
# cDBbpFkwVzELMAkGA1UEBhMCR0IxGDAWBgNVBAoTD1NlY3RpZ28gTGltaXRlZDEu
# MCwGA1UEAxMlU2VjdGlnbyBQdWJsaWMgVGltZSBTdGFtcGluZyBSb290IFI0NgIR
# AJCsCHIg/cWnxGtcxw33PQYwgbwEFIU9Yy2TgoJhfNCQNcSR3pLBQtrHMIGjMIGO
# pIGLMIGIMQswCQYDVQQGEwJVUzETMBEGA1UECBMKTmV3IEplcnNleTEUMBIGA1UE
# BxMLSmVyc2V5IENpdHkxHjAcBgNVBAoTFVRoZSBVU0VSVFJVU1QgTmV0d29yazEu
# MCwGA1UEAxMlVVNFUlRydXN0IFJTQSBDZXJ0aWZpY2F0aW9uIEF1dGhvcml0eQIQ
# NsKwvXwbOuejs902y8l1aDANBgkqhkiG9w0BAQEFAASCAgCZMcxxehXira7p24C0
# mzm8L3QyBpF8CjSBMrZKoWxmEAyz9SXg+IV5EpC1KuCwVUJ1uOg0R3LywewSe1S9
# BH7O0xzQ+b7GwbRxrrFR+fHcFt2jOFmS5djkqVPujWsk/GtGfX77yXu0j3yktaNb
# 58bwo+846LMrx2F3mm5XM5w8XHYqqKaz44D/wtooRkf8aXPJCtdi1YpEedppCpmG
# AbOYt8mgEi/4V+LTVZt5fFo2T0hpi7dksDFBB8ZfBPBNrNRcqpEkqlS9crA6MKfZ
# amFnoUotmmV/3z6LKbMkymNvg3a3YuoBhz7Svedc1MsX/bcVilcTdXrIwzspygAg
# F8V0oI0z+v7SaeeLqvxUzgLER5HnxcfaAupRnMtDER/JlCk+hym5Dj43WIGBDNwF
# cJ+CJh2MYANHJiqNgcAg5xQs31mw5cKi8zPaC0nX2PSAKeeWl9cfcomGGu9RD7fM
# jtHZqoztGxwcxdcK//CyhWqkCX8IVFt+FxLdXTFL6l5f4Iq0ng0YD4gyxHjmo07i
# p2fUeSsK5lsj6jAdrmIWbrUa5q+NfMbHRmiYzqMDI+ixhXNJ1dkxt8CMXiw0bD0H
# vS8bIKRrNUo4dijTUvpmt4+vUDHZdPKDJqup50TMFkTgHTrf9XaY2oG22VWLE771
# kJ+T58xjyQEptJQIhwDYPSKuag==
# SIG # End signature block
