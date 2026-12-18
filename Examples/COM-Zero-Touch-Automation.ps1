<#
.SYNOPSIS
    HPE Compute Ops Management Zero Touch Automation Example

.DESCRIPTION
    Demonstrates complete end-to-end automation for onboarding HPE servers into HPE GreenLake and 
    Compute Ops Management. This script automates the entire lifecycle from workspace provisioning 
    through server configuration, policy management, and optional cleanup. It showcases best 
    practices for programmatic infrastructure deployment and provides a foundation for building 
    production-ready automation workflows.
    
    This example serves as both a learning tool and a production template, demonstrating how to:
    - Programmatically provision and configure HPE GreenLake workspaces
    - Automate server onboarding at scale with minimal manual intervention
    - Apply consistent configuration policies across your infrastructure
    - Implement monitoring and maintenance automation
    - Optimize cleanup operations by saving and restoring workspace sessions to avoid unnecessary re-authentication delays
    - Safely tear down test environments with comprehensive cleanup
    
    Workflow Steps:
    1. Module Import and Authentication
       - Validates network connectivity to iLO management interfaces
       - Imports HPECOMCmdlets PowerShell module
       - Authenticates to HPE GreenLake platform
    
    2. Workspace Provisioning
       - Creates a new HPE GreenLake workspace with location details
       - When an organization is specified, creates it directly inside the organization
         (requires HPECOMCmdlets 1.0.28+; otherwise it is created standalone and joined in step 4)
       - Connects to the newly created workspace
    
    3. User Provisioning
       - Creates additional workspace users with appropriate roles
       - Configures user permissions and access
    
    4. Organization Integration (Optional)
       - Joins workspace to organization for SSO and identity governance (skipped when already created inside it)
       - Assigns organization-level roles to users
       - Saves workspace session for later restoration during cleanup
    
    5. Service Enablement
       - Enables Compute Ops Management service in specified region
       - Assigns COM administrator roles to users
    
    6. Location Management
       - Creates physical location with contact information
       - Configures location details for device assignment
    
    7. Subscription Configuration
       - Adds subscription keys to workspace
       - Configures auto-subscription policy (ENHANCED tier)
       - Enables auto-reassign subscription policy
    
    8. Server Onboarding
       - Generates activation keys for each server
       - Connects iLO interfaces to Compute Ops Management in parallel ($OnboardingThrottleLimit)
       - Monitors onboarding progress and validates success
    
    9. Device Configuration
       - Assigns devices to physical location
       - Applies device tags for organization and filtering
       - Sets service delivery contacts
    
    10. Server Settings Creation
        - Creates BIOS settings with workload profiles
        - Configures storage settings with RAID volumes
        - Creates firmware baseline settings for each generation
        - Defines iLO security and management settings
    
    11. Group Management
        - Creates server group with auto-apply policies
        - Adds servers to group for centralized management
        - Configures group settings for BIOS, firmware, storage, and iLO
    
    12. Notification Configuration
        - Enables email notifications for daily summaries
        - Configures alerts for service events and critical issues
    
    13. Firmware Update Scheduling
        - Schedules firmware update for server group
        - Configures update parameters and timing
    
    14. Optional Cleanup (prompted at end or via -OnlyCleanup)
        - Validates or restores workspace session for optimal performance
        - Removes device assignments from COM service
        - Disconnects iLOs from Compute Ops Management
        - Removes subscriptions and additional users
        - Disables Compute Ops Management service
        - Permanently removes devices from workspace or moves them to a parking lot workspace (if configured)
        - Validates workspace deletion prerequisites
        - Deletes the workspace and confirms cleanup success

.NOTES
    Prerequisites:
    - HPECOMCmdlets PowerShell module v1.0.24+ (Install-Module HPECOMCmdlets)
    - Valid HPE GreenLake credentials 
    - Network access to iLO management interfaces
    - Valid Compute Ops Management subscription key
    
    Before Running:
    - Update the configuration section with your environment details
    - Ensure iLO credentials are correct
    - Verify subscription key is valid
    - Review and customize settings to match your requirements

    Implementation Details:
    This script implements an optimized cleanup workflow by saving the workspace session 
    immediately after provisioning completes. When cleanup is initiated, the script attempts 
    to reuse this saved session via Restore-HPEGLSession to avoid unnecessary re-authentication 
    delays. If the saved session is no longer valid, the script automatically falls back to 
    creating a fresh connection. This approach significantly reduces cleanup execution time 
    while maintaining reliability.
    
    The cleanup workflow sequence is:
    1. Provisioning Phase → Saves workspace session for later reuse
    2. Optional Cleanup Phase → Validates and reuses saved session (or reconnects if needed)
    3. Resource Cleanup → Removes assignments, subscriptions, users, and services
    4. Device Management → Permanently removes devices from workspace or moves them to parking lot workspace (if configured)
    5. Session Restoration → Restores saved session (fast path) or reconnects (fallback)
    6. Workspace Deletion → Validates prerequisites and performs clean removal
    
    This optimized approach reduces total cleanup time by 30-50% compared to full 
    re-authentication, particularly valuable in automated testing and CI/CD pipelines.
    
    Author: HPE
    Version: 1.8
    Last Updated: December 2026

.PARAMETER OnlyProvision
    When specified, runs only the provisioning workflow (Steps 1-13) without executing the cleanup 
    phase. Use this switch when you want to create and configure the environment but skip the 
    optional cleanup prompt at the end.
    
    Cannot be used together with -OnlyCleanup parameter.

.PARAMETER OnlyCleanup
    When specified, skips the provisioning workflow and runs only the cleanup phase. Use this switch 
    to clean up an existing workspace that was previously provisioned. The workspace name must match 
    the configuration in the script.
    
    IMPORTANT: When using this parameter, you must also specify -WorkspaceName with the exact name 
    of the workspace to delete (since the default configuration uses a random workspace name).
    
    Useful for:
    - Cleaning up test environments from previous runs
    - Deleting workspaces created manually or by other processes
    - Re-running cleanup after a partial or failed cleanup attempt
    
    Cannot be used together with -OnlyProvision parameter.

.PARAMETER WorkspaceName
    Specifies the exact workspace name to use. When provided, this overrides the default randomly 
    generated workspace name in the configuration.
    
    This parameter is:
    - Optional for normal runs and -OnlyProvision (defaults to random name if not specified)
    - Strongly recommended for -OnlyCleanup (to specify which workspace to delete)
    
    Example: "Production-Workspace-1234"

.PARAMETER ServersCsvPath
    Specifies the path to a CSV file listing the servers to onboard. When provided, this overrides
    both $ServersCsvFile and the $Servers list defined in the configuration section.

    Required columns : iLOIP, iLOUsername
    Optional columns : iLOPassword, Model, SerialNumber, Description (Model and SerialNumber are
                       only used for display in the onboarding report)

    Servers without an iLOPassword value use a shared iLO password that the script prompts for
    once at startup. Omitting the iLOPassword column is recommended to avoid storing passwords in
    clear text.

    Example CSV content:
        iLOIP,iLOUsername,Model,SerialNumber
        192.168.1.100,Administrator,DL360 Gen11,XXXXXXXXXX
        192.168.1.101,Administrator,DL360 Gen11,XXXXXXXXXX

.EXAMPLE
    .\COM-Zero-Touch-Automation.ps1
    
    Runs the complete Zero Touch Automation workflow with the configuration defined in the script.

    Output summary:

    HPE COMPUTE OPS MANAGEMENT - ZERO TOUCH AUTOMATION
    ================================================================================
    ℹ Started at: 5/29/2026 12:42 PM
    ℹ Workspace: Production-Workspace-8223

    STEP 1: Module Import and Authentication
    ================================================================================
    ℹ Validating network connectivity to iLO management interfaces...
    ✓ HPECOMCmdlets module v1.0.25 1.0.26 imported successfully
    ℹ Connecting to HPE GreenLake...
    ✓ Connected to HPE GreenLake successfully                                                                               
                                                                                                                            
    STEP 2: Workspace Creation
    ================================================================================
    ℹ Connecting to the management workspace of organization 'company.com'...
    ✓ Connected to 'company.com', the management workspace of 'company.com'
    ℹ Creating workspace 'Production-Workspace-8223' in organization 'company.com'...
    ✓ Workspace 'Production-Workspace-8223' created in organization 'company.com' successfully
    ℹ Connecting to workspace: Production-Workspace-8223...
    ✓ Connected to workspace 'Production-Workspace-8223' successfully                                                       
    ℹ Setting workspace icon...
    ✓ Workspace icon set successfully                                                                                       

    STEP 3: User Provisioning
    ================================================================================
    ℹ Creating user: operations@company.com...
    ✓ User 'operations@company.com' created with role 'Workspace Administrator'                                             

    STEP 4: Join organization to enable SSO, user groups, or identity governance
    ================================================================================
    ✓ Workspace is already part of 'company.com' organization
    ℹ Assigning organization workspace viewer role to admin@company.com...
    ✓ Organization workspace viewer role assigned to admin@company.com                                                 
    ✓ Workspace session saved for later restoration

    STEP 5: Enable Compute Ops Management Service
    ================================================================================
    ℹ Enabling Compute Ops Management in region: us-west...
    ✓ Compute Ops Management service enabled in region 'us-west'                                                            
    ℹ Assigning COM administrator roles...
    ✓ COM administrator role assigned to admin@company.com                                                                          
    ✓ COM administrator role assigned to operations@company.com                                                             

    STEP 6: Location Creation
    ================================================================================
    ℹ Creating location: Primary Data Center...
    ✓ Location 'Primary Data Center' created successfully                                                                   

    STEP 7: Add Subscriptions and Configure Policies
    ================================================================================
    ℹ Adding subscription key: xxxxxxxx...
    ✓ Subscription key added successfully                                                                                   
    ℹ Configuring auto-subscription policy to ENHANCED tier...
    ✓ Auto-subscription policy configured to ENHANCED tier                                                                  
    ℹ Enabling auto-reassign subscription policy...
    ✓ Auto-reassign subscription policy enabled                                                                             

    STEP 8: Server Onboarding (3 servers)
    ================================================================================
    ✓ Activation key generated: 8FB6KAS7Z
    ℹ Connecting 3 iLO(s) to Compute Ops Management in parallel (up to 3 at a time)...
    ✓ [1/3] iLO 192.168.1.101 (DL145 Gen11) connected to Compute Ops Management in 02:41
    ✓ [2/3] iLO 192.168.1.100 (DL145 Gen11) connected to Compute Ops Management in 02:58
    ✓ [3/3] iLO 192.168.1.102 (DL145 Gen11) connected to Compute Ops Management in 03:12

      iLO IP          Model         Serial       Result      Attempts   Duration
      -------------   -----------   ----------   ---------   --------   --------
      192.168.1.100   DL145 Gen11   xxxxxxxxxx   Connected   1          02:58
      192.168.1.101   DL145 Gen11   xxxxxxxxxx   Connected   1          02:41
      192.168.1.102   DL145 Gen11   xxxxxxxxxx   Connected   1          03:12

    ℹ 3 of 3 iLO(s) successfully initiated connection to COM in 00:03:14 (parallel)
    ℹ Waiting for all 3 server(s) to appear as connected in COM (timeout: 7 min)...
    ✓ iLO 192.168.1.100 is now connected in COM (1/3)
    ✓ iLO 192.168.1.101 is now connected in COM (2/3)                                                                     
    ✓ iLO 192.168.1.102 is now connected in COM (3/3)                                                                     
                                                                                                                            
    STEP 9: Device Configuration
    ================================================================================
    ℹ Found 3 device(s) in workspace                                                                                        
    ℹ Setting device location to 'Primary Data Center'...
    ✓ Device location set to 'Primary Data Center'                                                                          
    ℹ Adding device tags: Environment=Production, Application=WebServices, Tier=Frontend...
    ✓ Device tags added successfully                                                                                        
    ℹ Setting service delivery contact to operations@company.com...
    ✓ Service delivery contact set to operations@company.com                                                                             

    STEP 10: Create Server Settings
    ================================================================================
    ℹ Creating BIOS setting: Production-BIOS-Settings...
    ✓ BIOS setting 'Production-BIOS-Settings' created successfully                                                          
    ℹ Creating storage setting: Production-Storage-RAID...
    ✓ Storage setting 'Production-Storage-RAID' created successfully                                                        
    ℹ Creating firmware setting with latest baselines...
    ℹ Gen10: 2026.03.00.00, Gen11: 2026.03.00.00, Gen12: 2026.03.00.00                                                      
    ✓ Firmware setting 'Production-Firmware-Baseline' created with latest baselines                                         
    ℹ Creating iLO setting: Production-iLO-Settings...
    ✓ iLO setting 'Production-iLO-Settings' created successfully                                                            

    STEP 11: Create Group and Add Servers
    ================================================================================
    ℹ Creating group: Production-Web-Servers...
    ✓ Group 'Production-Web-Servers' created successfully with server settings applied (BIOS, iLO, Firmware and Storage settings) and group policies
    ℹ Adding servers to group 'Production-Web-Servers'...
    ✓ Server added to group 'Production-Web-Servers' — Serial: xxxxxxxxxx, iLO IP: 192.168.1.100                              
    ✓ Server added to group 'Production-Web-Servers' — Serial: xxxxxxxxxx, iLO IP: 192.168.1.101
    ✓ Server added to group 'Production-Web-Servers' — Serial: xxxxxxxxxx, iLO IP: 192.168.1.102

    STEP 12: Enable Email Notifications
    ================================================================================
    ℹ Enabling email notification policies...
    ✓ Email notification policies enabled successfully                                                                      

    STEP 13: Schedule Firmware Update
    ================================================================================
    ℹ Scheduling firmware update for group 'Production-Web-Servers' on 6/28/2026 12:50 PM...
    ✓ Firmware update scheduled for 6/28/2026 12:50 PM                                                                      

    AUTOMATION COMPLETED
    ================================================================================
    ✓ Zero Touch Automation workflow completed!
    ℹ Workspace: Production-Workspace-8223
    ℹ Region: us-west
    ℹ Servers Onboarded: 3
    ℹ Duration: 00:08:14
    ℹ Completed at: 5/29/2026 12:51 PM

    Next Steps:
    1. Log in to HPE GreenLake portal to verify workspace and server configuration
    2. Review server settings and adjust as needed for your environment
    3. Monitor firmware update schedule and server health
    4. Configure additional automation workflows as required



    OPTIONAL CLEANUP
    ================================================================================
    ℹ You can clean up the environment now (removes workspace and all resources) or keep it active for testing and exploration. To clean up later, run the script with the parameters: -WorkspaceName Production-Workspace-8223 -OnlyCleanup


    Do you want to clean up the environment now? (Y/N): y

    ENVIRONMENT CLEANUP
    ================================================================================
    ℹ Starting cleanup process for workspace: Production-Workspace-8223
    ✓ Workspace session is still valid, proceeding with cleanup...
    ℹ Found 3 device(s) in workspace                                                                                        
    ℹ Removing device assignments from service...
    ✓ Device(s) removed from service                                                                                        
    ℹ Disconnecting 3 iLO(s) from Compute Ops Management in parallel (up to 3 at a time)...
    ✓ [1/3] iLO 192.168.1.101 disconnected from COM (was: Connected)
    ✓ [2/3] iLO 192.168.1.100 disconnected from COM (was: Connected)
    ✓ [3/3] iLO 192.168.1.102 disconnected from COM (was: Connected)
    ℹ Removing Compute Ops Management service...
    ✓ Compute Ops Management service removed from region 'us-west'                                                          
    ℹ Waiting for service removal to propagate...
    ℹ Removing subscription(s)...
    ✓ Subscription(s) removed                                                                                               
    ℹ Removing additional user...
    ✓ Additional user(s) removed: operations@company.com                                                                    
    ℹ No parking lot workspace configured. Permanently removing 3 device(s) from workspace...
    ✓ Device 'xxxxxxxxxx' permanently removed from workspace                                                                
    ✓ Device 'xxxxxxxxxx' permanently removed from workspace                                                                
    ✓ Device 'xxxxxxxxxx' permanently removed from workspace                                                                
    ℹ Restoring workspace session for 'Production-Workspace-8223'...
    ✓ Workspace session restored for 'Production-Workspace-8223'                                                            
    ℹ Validating workspace deletion prerequisites...                                                                        
    ✓ Workspace is clean and ready for deletion                                                                             
    ℹ Deleting workspace 'Production-Workspace-8223'...
    ✓ Workspace 'Production-Workspace-8223' deleted successfully                                                            

    CLEANUP COMPLETED
    ================================================================================
    ✓ Environment cleanup completed successfully!
    ℹ Workspace: Production-Workspace-8223
    ℹ Cleanup Duration: 00:01:12
    ℹ Completed at: 5/29/2026 12:56 PM
    ℹ Total Script Duration (Provisioning + Cleanup): 00:09:26

.EXAMPLE
    .\COM-Zero-Touch-Automation.ps1 -OnlyProvision
    
    Runs only the provisioning workflow (Steps 1-13), creating and configuring the workspace and 
    servers without prompting for cleanup. The workspace remains active after the script completes.
    
    Use this when you want to:
    - Set up an environment for long-term use or testing
    - Provision infrastructure that will be cleaned up later
    - Skip the cleanup prompt and end immediately after provisioning

.EXAMPLE
    .\COM-Zero-Touch-Automation.ps1 -OnlyCleanup
    
    Runs only the cleanup workflow, deleting an existing workspace and all associated resources. 
    The workspace name must match the $WorkspaceConfig.Name defined in the script configuration.
    
    Use this when you want to:
    - Clean up a workspace from a previous provisioning run
    - Delete test environments without re-provisioning
    - Retry cleanup after a partial or failed cleanup attempt
    
    Note: Ensure the workspace name in the configuration matches the workspace you want to delete.

.EXAMPLE
    .\COM-Zero-Touch-Automation.ps1 -OnlyCleanup -WorkspaceName "Production-Workspace-1234"
    
    Runs only the cleanup workflow for the specific workspace "Production-Workspace-1234". This is 
    the recommended approach when using -OnlyCleanup, as it explicitly specifies which workspace to 
    delete (avoiding issues with the randomly generated default name).

.EXAMPLE
    .\COM-Zero-Touch-Automation.ps1 -WorkspaceName "MyCustomWorkspace"
    
    Runs the complete workflow (provisioning and optional cleanup) using a specific workspace name 
    instead of the randomly generated default. Useful when you want a predictable workspace name for 
    easier identification or later cleanup.

.EXAMPLE
    .\COM-Zero-Touch-Automation.ps1 -ServersCsvPath .\COM-Zero-Touch-Automation-Servers.csv

    Runs the complete workflow and onboards the servers listed in the CSV file instead of the
    $Servers list defined in the configuration section. See -ServersCsvPath for the CSV format.

.WHATSNEW
    v1.8 - December 2026
     - Step 8 now onboards all iLOs to Compute Ops Management in parallel instead of one after the
       other, greatly reducing onboarding time for multiple servers. Concurrency is controlled by
       $OnboardingThrottleLimit in the Configuration section (default: 10).
     - Improved Step 8 terminal reporting: a live progress display shows the current phase and
       elapsed time of every server being onboarded, a result line is printed as soon as each
       server finishes, and a color-coded summary table (result, attempts, duration) is displayed
       once all servers are processed.
     - Added support for loading the list of servers to onboard from a CSV file, either with the
       new -ServersCsvPath parameter or the $ServersCsvFile variable in the Configuration section.
       The CSV must contain the iLOIP and iLOUsername columns (iLOPassword, Model and SerialNumber
       are optional). The file is validated at startup: missing columns, empty values and duplicate
       iLO IPs are reported before any change is made. When no CSV is specified, the $Servers list
       is used.
     - The iLO password is now optional for each server. When a server has no iLOPassword, the
       script prompts once at startup for a shared iLO password, so passwords no longer need to be
       stored in clear text in the script or CSV file.
     - The cleanup phase now disconnects the iLOs from Compute Ops Management in parallel (same
       concurrency limit as onboarding), reporting each server as soon as it finishes. The iLOs are
       found from the servers managed in the workspace, so no server list is needed for cleanup
       (-OnlyCleanup works without -ServersCsvPath). iLOs that are not in the server list use the
       'Administrator' account with the shared iLO password.
     - The cleanup phase now always disables the COM connection on each iLO, including iLOs that
       report 'Disabled by HPE Compute Ops Management' after the servers are removed from the service,
       so no iLO is left half-connected. The HPEiLOCmdlets module is no longer required.
     - Server onboarding and iLO disconnection now retry transient failures (network or TLS errors, busy
       iLOs, errors raised after the iLO was connected) up to 3 times per server. Failures that a retry
       cannot fix, such as invalid credentials or an unsupported iLO, are reported immediately.
    v1.7 - November 2026
     - Workspaces can now be created directly inside an organization. When $OrganizationName is set,
       Step 2 connects to the organization's management workspace and creates the new workspace with
       New-HPEGLWorkspace -InOrganization, so the organization manages it from the start and Step 4 no
       longer needs to join it. This matters when the organization governs your users' domain: a
       workspace created standalone by such users can lose its access a few minutes after creation.
       Requires HPECOMCmdlets v1.0.28+ and organization administrator rights. With an older module
       version, or if the organization cannot be reached, the script falls back to the previous
       behavior (standalone workspace, then joined to the organization in Step 4), so it still runs
       with HPECOMCmdlets v1.0.26 and v1.0.27.
     - Added a wait before connecting to the newly created workspace in Step 2. A new workspace can
       take a few seconds to appear in your workspace list; the script now waits for it (up to 60s)
       instead of failing with "Workspace not found or not accessible".

    v1.6 - June 2026
     - Clarified the $UseSSOAuth authentication mode in the Configuration section to account for
       password-based SSO (new in HPECOMCmdlets v1.0.26). Set $UseSSOAuth = $true ONLY for
       PASSWORDLESS SSO accounts (push/TOTP, no password) — this path requires an interactive
       approval and is not suitable for unattended automation. Set $UseSSOAuth = $false (default)
       for everything else, including PASSWORD-BASED SSO accounts (Okta, Entra ID, PingID), where
       federation is auto-detected via -Credential. With a securely stored credential, the
       password-based SSO path now enables truly unattended SSO automation. No executable logic
       changed — only the guidance and comments were corrected. Requires HPECOMCmdlets v1.0.26+.
     - Documented the HPE Secure Gateway onboarding alternative. Step 8 of this script onboards
       servers by their iLO IP using Connect-HPEGLDeviceComputeiLOtoCOM (direct connection), which
       is the right approach for this script. For estates where the iLOs sit behind an HPE Secure
       Gateway, the module now also provides a native, gateway-driven batch onboarding path
       (Invoke-HPECOMSecureGatewayServerDiscovery / Get-HPECOMSecureGatewayServerDiscovery /
       Connect-HPECOMSecureGatewayDiscoveredServer, new in HPECOMCmdlets v1.0.26): it discovers
       every iLO behind the gateway and onboards them in a single batch job, auto-generating the
       activation key and updating iLO firmware where required. A note above Step 8 now points to
       this option. No executable logic changed.
     - Added activation-key onboarding retry in Step 8. Onboarding can intermittently fail with
       'ActivationKeyRequired' when a workspace/activation key was just created and the
       key-to-subscription assignment is still propagating across the COM backend. Each server is
       now retried up to 3 times (30s apart) when this transient error is returned; all other
       failures still surface immediately. This pairs with the matching retry now built into
       Connect-HPEGLDeviceComputeiLOtoCOM (HPECOMCmdlets v1.0.26+).
     - Added a short delay before setting the workspace icon in Step 2. A brief Start-Sleep is now
       performed after connecting to a freshly created workspace and before calling
       Set-HPEGLWorkspace -LogoPath, to ensure the workspace is fully initialized.

    v1.5 - June 2026
     - When $ParkingLotWorkspace is not configured, devices are now permanently removed from the
       workspace during cleanup using Remove-HPEGLDevice instead of blocking workspace deletion.
       If $ParkingLotWorkspace is set, the previous behavior (move to parking lot) is preserved.
       Requires HPECOMCmdlets v1.0.26 or later.

    v1.4 - May 2026
     - Changed $AdditionalUser (single hashtable) to $AdditionalUsers (array of hashtables) in
       the Configuration section, allowing multiple users to be provisioned in Steps 3, 4, and 5.
       Add additional entries to the array to provision more users.
     - Replaced post-workspace Connect-HPEGL with Connect-HPEGLWorkspace for a fast token-only
       workspace switch after creation, avoiding an unnecessary SSO re-authentication round-trip.
     - Added $SkipToCleanup failsafe in Step 7: if all subscription keys fail, Steps 8-13 are
       skipped and the script proceeds directly to the cleanup phase.

    v1.3 - May 2026
     - Added $UseSSOAuth variable in the Configuration section to switch between federated SSO
       authentication (Microsoft Entra ID, Okta, PingID) and standard credential-based login.
       When set to $true, all Connect-HPEGL calls throughout the script use -PasswordlessSSOEmail $MyEmail
       (no password prompt). When set to $false (default), the original Get-Credential prompt
       is used. Requires HPECOMCmdlets v1.0.25 or later for full SSO support.
     - Added Icon key to $WorkspaceConfig in the Configuration section. When set to a valid PNG
       or JPEG file path (max 1 MB), the script automatically calls Set-HPEGLWorkspace -LogoPath
       after workspace creation to upload the image as the workspace logo. Leave the value as
       $null or remove it to skip icon upload.

    v1.2 - April 2026
     - Optimized cleanup workflow: workspace session is now saved immediately after provisioning
       via Save-HPEGLSession and restored during cleanup via Restore-HPEGLSession to avoid
       unnecessary re-authentication delays. Automatically falls back to full re-authentication
       if the saved session is no longer valid.
     - Added workspace deletion prerequisites validation: the script now calls
       Remove-HPEGLWorkspace -ValidatePrerequisites before attempting deletion, reports any
       blocking resources, and skips deletion when the workspace is not clean.
     - Added retry logic for workspace deletion: up to 3 attempts with 10-second delays between
       retries to handle transient API failures.
     - Improved parking lot device-move tracking: per-device failures are counted and workspace
       deletion is only attempted when all devices were successfully moved.
     - Adopted lazy credential acquisition: credentials are only prompted when no valid session
       exists, reducing unnecessary prompts in cleanup-only mode (-OnlyCleanup).

    v1.1 - March 2026
     - Added -WorkspaceName parameter to specify the target workspace name at runtime, overriding
       the randomly generated default. Required when using -OnlyCleanup to target a specific workspace.
     - Added -OnlyProvision and -OnlyCleanup switch parameters for running individual workflow
       phases independently.
     - Added $ParkingLotWorkspace support to move devices to an existing workspace before
       workspace deletion, enabling cleanup when devices cannot be removed directly.
     - Improved server onboarding wait logic with configurable timeout (5-minute base + 1 minute
       per server) and parallel progress tracking using a HashSet for connected IP addresses.

    v1.0 - February 2026
     - Initial release: complete end-to-end Zero Touch Automation workflow for HPE Compute Ops
       Management. Covers workspace provisioning, user management, organization join, COM service
       enablement, location creation, subscription management, server onboarding, device
       configuration (tags, location, service delivery contact), server settings (BIOS, storage,
       firmware, iLO), group creation with auto-apply policies, email notification configuration,
       firmware update scheduling, and optional full environment cleanup.

.LINK
    https://github.com/jullienl/HPE-COM-PowerShell-Library
    https://jullienl.github.io/PowerShell-library-for-HPE-GreenLake
    
#>

#Requires -Version 7.0
#Requires -Modules @{ ModuleName = 'HPECOMCmdlets'; ModuleVersion = '1.0.26' }

[CmdletBinding(DefaultParameterSetName = 'Default')]
param (
    
    [Parameter(ParameterSetName = "CleanupOnly")]
    [switch]$OnlyCleanup,
    
    [Parameter(ParameterSetName = "ProvisionOnly")]
    [switch]$OnlyProvision,
    
    [Parameter(Mandatory = $false)]
    [string]$WorkspaceName,

    [Parameter(Mandatory = $false)]
    [ValidateNotNullOrEmpty()]
    [string]$ServersCsvPath
)

# ============================================================================
#Region - CONFIGURATION SECTION - Customize these values for your environment
# ============================================================================

# HPE GreenLake Credentials
$MyEmail = "admin@company.com"  # Your HPE GreenLake account email

# Authentication Mode
# Set to $true ONLY if your federated (SSO) account uses PASSWORDLESS authentication
# (Microsoft Authenticator / Okta / PingID push or TOTP — no password). This path calls
# Connect-HPEGL -PasswordlessSSOEmail and requires an interactive push/TOTP approval,
# so it is NOT suitable for unattended automation.
#
# Set to $false (default) for everything else, including PASSWORD-BASED SSO:
#  - Standard (non-SSO) username/password accounts
#  - Password-based SSO accounts (Okta, Entra ID, PingID) — federation is auto-detected [v1.0.26+]
# This path calls Connect-HPEGL -Credential and, with a securely stored credential,
# enables truly unattended SSO automation.
$UseSSOAuth = $false

# Workspace Configuration
# Note: WorkspaceName parameter takes precedence if specified

$WorkspaceConfig = @{
    Name       = if ($WorkspaceName) { $WorkspaceName } else { "Production-Workspace-$(Get-Random -Maximum 9999)" }
    Email      = $MyEmail
    Type       = 'Standard enterprise workspace'
    Street     = "3000 Hanover Street"
    City       = "Palo Alto"
    State      = "CA"
    PostalCode = "94304"
    Country    = "United States"
    Icon       = $null # Optional: Set to the file path of a PNG or JPEG image (max 1 MB) to use as the workspace logo. Example: "C:\path\to\icon.png". Leave as $null to skip.

}

# Additional Users to Provision
$AdditionalUsers = @(
    @{
        Email            = "operations@company.com"
        Role             = 'Workspace Administrator'
        SendWelcomeEmail = $true
    }
    # @{
    #     Email            = "another.user@example.com"
    #     Role             = 'Workspace Administrator'
    #     SendWelcomeEmail = $true
    # }
)

# Organization Name (for SSO, user groups, identity governance) (optional)
# When set, the workspace is created directly inside this organization (HPECOMCmdlets 1.0.28+):
# you must be an administrator of the organization. With older module versions, it is created
# standalone and then joined to the organization.

# TEST SCENARIO 1 - Standalone Workspace (Fastest, No Org Permissions Needed):
# $OrganizationName = $null  # Workspace stays standalone, easy cleanup

# TEST SCENARIO 2 - Organization Workspace (Requires Org Admin Role for Deletion):
$OrganizationName = "company.com"  # Workspace is created in (or joins) the organization, tests org permissions


# Compute Ops Management Region
# Options: "us-west", "us-east", "eu-central", "ap-northeast", "ap-southeast"
$COMRegion = "us-west"

# Location Configuration
$LocationConfig = @{
    Name                = "Primary Data Center"
    Description         = "Main production data center"
    Street              = "3000 Hanover Street"
    City                = "Palo Alto"
    State               = "CA"
    PostalCode          = "94304"
    Country             = "United States"
    PrimaryContactEmail = $MyEmail
}

# Subscription Keys (obtain from HPE GreenLake portal)
$SubscriptionKeys = @(
    "YOUR-SUBSCRIPTION-KEY-1-HERE",
    "YOUR-SUBSCRIPTION-KEY-2-HERE"
)

# Servers to onboard - Option 1: CSV file (takes precedence over the $Servers list below)
# Required columns: iLOIP, iLOUsername. Optional: iLOPassword, Model, SerialNumber, Description
# Example:
#   iLOIP,iLOUsername,Model,SerialNumber
#   192.168.1.100,Administrator,DL360 Gen11,XXXXXXXXXX
# Servers without an iLOPassword use a shared iLO password that the script prompts for once at startup,
# which avoids storing passwords in clear text in the CSV file.
# Note: -ServersCsvPath parameter takes precedence if specified
$ServersCsvFile = if ($ServersCsvPath) { $ServersCsvPath } else { $null }
# $ServersCsvFile = ".\COM-Zero-Touch-Automation-Servers.csv"  # Sample file provided with this script

# Servers to onboard - Option 2: inline list (used when no CSV file is specified)
# iLOPassword is optional: remove it to be prompted once for a shared iLO password instead
$Servers = @(
    @{
        iLOIP       = "192.168.1.100"
        iLOUsername = "Administrator"
        iLOPassword = "YouriLOPassword1"
        Model       = "DL360 Gen11"
        Description = "Production Web Server 1"
    },
    @{
        iLOIP       = "192.168.1.101"
        iLOUsername = "Administrator"
        iLOPassword = "YouriLOPassword2"
        Model       = "DL360 Gen11"
        Description = "Production Web Server 2"
    },
    @{
        iLOIP       = "192.168.1.102"
        iLOUsername = "Administrator"
        iLOPassword = "YouriLOPassword3"
        Model       = "DL360 Gen11"
        Description = "Production Web Server 3"
    }
)

# Maximum number of iLOs processed simultaneously (Step 8 onboarding and cleanup iLO disconnect)
$OnboardingThrottleLimit = 10

# Device Tags (Key-Value pairs)
$DeviceTags = "Environment=Production, Application=WebServices, Tier=Frontend"

# Server Settings Configuration
$SettingsConfig = @{
    BiosSettingName       = "Production-BIOS-Settings"
    BiosWorkloadProfile   = "Virtualization - Max Performance"
    BiosASREnabled        = $true
    BiosASRTimeout        = "Timeout10"
    
    StorageSettingName    = "Production-Storage-RAID"
    StorageDescription    = "Standard RAID configuration for production servers"
    
    FirmwareSettingName   = "Production-Firmware-Baseline"
    FirmwareDescription   = "Latest firmware baselines for production servers"
    
    iLOSettingName        = "Production-iLO-Settings"
    iLODescription        = "Secure iLO settings for production environment"
    iLOVirtualMedia       = "Enabled"
    iLOPasswordComplexity = "Enabled"
    iLOWebServerSSL       = "Enabled"
    iLOThirdPartyFirmware = "Disabled"
}

# Group Configuration
$GroupConfig = @{
    Name                              = "Production-Web-Servers"
    Description                       = "Production web server fleet"
    AutoBiosApplyOnAdd                = $false
    AutoIloApplyOnAdd                 = $true
    AutoFirmwareUpdateOnAdd           = $false
    PowerOffServerAfterFirmwareUpdate = $false
    FirmwareDowngradeAllowed          = $false
    AutoStorageVolumeCreationOnAdd    = $false
    AutoStorageVolumeDeletionOnAdd    = $false
    TagUsedForAutoAddServer           = "Application=WebServices"
}

# Email Notification Settings
$EmailNotifications = @{
    DailySummary                      = $true
    ServiceEventAndCriticalAndWarning = $true
}

# Firmware Update Schedule (days from now)
$FirmwareUpdateInDays = 30

# Parking Lot Workspace (for cleanup - optional)
# If specified, devices will be moved here before workspace deletion
# If not specified, devices will be permanently removed from the workspace during cleanup
$ParkingLotWorkspace = $null  
# $ParkingLotWorkspace = "MyParkingLotWorkspace"  

#EndRegion


# ============================================================================
#Region - SCRIPT EXECUTION - Do not modify below unless you know what you're doing
# ============================================================================

# Color-coded output functions
function Write-Success {
    param([string]$Message)
    Write-Host "✓ $Message" -ForegroundColor Green
}

function Write-Failure {
    param([string]$Message)
    Write-Host "✗ $Message" -ForegroundColor Red
}

function Write-SectionHeader {
    param([string]$Message)
    Write-Host "`n$Message" -ForegroundColor Cyan
    Write-Host ("=" * 80) -ForegroundColor Cyan
}

function Write-Info {
    param([string]$Message)
    Write-Host "ℹ $Message" -ForegroundColor Yellow
}

# Start Script Execution
$ErrorActionPreference = "Stop"
$StartTime = Get-Date
Clear-Host

Write-SectionHeader "HPE COMPUTE OPS MANAGEMENT - ZERO TOUCH AUTOMATION"
Write-Info "Started at: $($StartTime.ToString('g'))"
Write-Info "Workspace: $($WorkspaceConfig.Name)"

# Load the server list from CSV when one is specified
if ($ServersCsvFile) {
    if (-not (Test-Path -LiteralPath $ServersCsvFile -PathType Leaf)) {
        Write-Failure "Servers CSV file '$ServersCsvFile' cannot be found."
        exit 1
    }

    try {
        $CsvRows = @(Import-Csv -LiteralPath $ServersCsvFile)
    }
    catch {
        Write-Failure "Failed to read servers CSV file '$ServersCsvFile': $($_.Exception.Message)"
        exit 1
    }

    if ($CsvRows.Count -eq 0) {
        Write-Failure "Servers CSV file '$ServersCsvFile' does not contain any server."
        exit 1
    }

    $CsvColumns = $CsvRows[0].PSObject.Properties.Name
    $MissingColumns = @('iLOIP', 'iLOUsername' | Where-Object { $_ -notin $CsvColumns })
    if ($MissingColumns) {
        Write-Failure "Servers CSV file '$ServersCsvFile' is missing required column(s): $($MissingColumns -join ', '). Found: $($CsvColumns -join ', ')"
        exit 1
    }

    $CsvErrors = [System.Collections.ArrayList]::new()
    $Servers = @(
        for ($i = 0; $i -lt $CsvRows.Count; $i++) {
            $Row = $CsvRows[$i]
            $LineNumber = $i + 2   # +1 for the header line, +1 for 1-based numbering
            $Entry = [ordered]@{}
            foreach ($Column in $CsvColumns) {
                # Passwords are kept as-is: leading/trailing spaces may be part of them
                $Entry[$Column] = if ($Column -eq 'iLOPassword') { "$($Row.$Column)" } else { "$($Row.$Column)".Trim() }
            }

            if (-not $Entry.iLOIP) { [void]$CsvErrors.Add("Line ${LineNumber}: iLOIP is empty"); continue }
            if (-not $Entry.iLOUsername) { [void]$CsvErrors.Add("Line ${LineNumber}: iLOUsername is empty for iLO $($Entry.iLOIP)"); continue }

            [pscustomobject]$Entry
        }
    )

    $DuplicateIPs = @($Servers | Group-Object iLOIP | Where-Object Count -gt 1 | ForEach-Object Name)
    foreach ($IP in $DuplicateIPs) { [void]$CsvErrors.Add("iLO $IP is listed more than once") }

    if ($CsvErrors.Count -gt 0) {
        Write-Failure "Servers CSV file '$ServersCsvFile' contains $($CsvErrors.Count) error(s):"
        foreach ($CsvError in $CsvErrors) { Write-Host "    - $CsvError" -ForegroundColor Red }
        exit 1
    }

    Write-Success "$($Servers.Count) server(s) loaded from '$ServersCsvFile'"
}
else {
    $Servers = @($Servers | Where-Object { $_ })
    if ($Servers.Count -gt 0) {
        Write-Info "$($Servers.Count) server(s) loaded from the script configuration"
    }
}

# The server list is only required for provisioning: cleanup finds the servers in the workspace itself
if ($Servers.Count -eq 0 -and -not $OnlyCleanup) {
    Write-Failure "No servers to onboard. Use -ServersCsvPath, set `$ServersCsvFile or define the `$Servers list in the configuration section."
    exit 1
}

# Normalize optional display fields used by the onboarding report
$Servers = @($Servers | Where-Object { $_ } | ForEach-Object {
    $Server = [pscustomobject]$_
    foreach ($Field in 'Model', 'SerialNumber') {
        if (-not $Server.$Field) { $Server | Add-Member -NotePropertyName $Field -NotePropertyValue 'N/A' -Force }
    }
    $Server
})

# Shared iLO password for iLOs without their own iLOPassword value, resolved once on first use
function Get-SharediLOPassword {
    if (-not $script:SharediLOPassword) {
        $script:SharediLOPassword = Read-Host -AsSecureString "Enter the iLO password to use for iLOs without an iLOPassword value"
    }
    $script:SharediLOPassword
}

# Resolve the iLO password of each server: its own iLOPassword value, or the shared password
$iLOPasswords = @{}
foreach ($Server in $Servers) {
    $iLOPasswords[$Server.iLOIP] = if ($Server.iLOPassword) { ConvertTo-SecureString $Server.iLOPassword -AsPlainText -Force } else { Get-SharediLOPassword }
}

#EndRegion


# ============================================================================
#Region - STEP 1: Module Import and Authentication
# ============================================================================
Write-SectionHeader "STEP 1: Module Import and Authentication"

# Validate iLO connectivity (required for provisioning; during cleanup, unreachable iLOs are handled gracefully by the disconnect section)
if (-not $OnlyCleanup) {
    Write-Info "Validating network connectivity to iLO management interfaces..."
    foreach ($Server in $Servers) {
        if (-not (Test-Connection -ComputerName $Server.iLOIP -Count 1 -Quiet)) {
            Write-Failure "iLO IP $($Server.iLOIP) is not reachable. Please check network connectivity."
            exit 1
        }
    }
}

try {
    Import-Module HPECOMCmdlets -ErrorAction Stop
    $moduleVersion = (Get-Module HPECOMCmdlets).Version
    Write-Success "HPECOMCmdlets module v$moduleVersion imported successfully"
}
catch {
    Write-Failure "Failed to import HPECOMCmdlets module: $($_.Exception.Message)"
    Write-Info "Install the module using: Install-Module HPECOMCmdlets"
    exit 1
}

if ($OnlyProvision -or -not $OnlyCleanup) {

    Write-Info "Connecting to HPE GreenLake..."
    try {
        if ($UseSSOAuth) {
            Connect-HPEGL -PasswordlessSSOEmail $MyEmail -ErrorAction Stop -WarningAction SilentlyContinue -RemoveExistingCredentials | Out-Null
        }
        else {
            $Credential = Get-Credential -UserName $MyEmail -Message "Enter your HPE GreenLake credentials"
            Connect-HPEGL -Credential $Credential -ErrorAction Stop -WarningAction SilentlyContinue -RemoveExistingCredentials | Out-Null
        }
        Write-Success "Connected to HPE GreenLake successfully"
    }
    catch {
        Write-Failure "Failed to connect to HPE GreenLake: $($_.Exception.Message)"
        exit 1
    }
}


#EndRegion

if ($OnlyProvision -or -not $OnlyCleanup) {

    # ============================================================================
    #Region - STEP 2: Workspace Creation
    # ============================================================================
    Write-SectionHeader "STEP 2: Workspace Creation"

    # When an organization is specified, create the workspace directly inside it (like Organization management >
    # Workspaces > Create workspace in the console). A workspace created standalone and joined afterwards can lose
    # its access when the organization governs the user's domain. -InOrganization requires HPECOMCmdlets 1.0.28+;
    # with an older module, or if the organization cannot be reached, the workspace is created standalone and
    # joined to the organization in STEP 4.
    $CreateInOrganization = $false
    if ($OrganizationName) {
        if (-not (Get-Command New-HPEGLWorkspace).Parameters.ContainsKey('InOrganization')) {
            Write-Info "HPECOMCmdlets v$moduleVersion cannot create a workspace inside an organization (requires v1.0.28+). The workspace will be created standalone, then joined to '$OrganizationName' in STEP 4."
        }
        else {
            try {
                Write-Info "Connecting to the management workspace of organization '$OrganizationName'..."

                # Organization lookups need a workspace session: if Connect-HPEGL did not select one, use the first available
                if (-not $Global:HPEGreenLakeSession.workspace) {
                    $FirstWorkspace = Get-HPEGLWorkspace -ErrorAction Stop | Select-Object -First 1
                    if ($FirstWorkspace) {
                        Connect-HPEGLWorkspace -Name $FirstWorkspace.company_name -NoProgress -ErrorAction Stop -WarningAction SilentlyContinue | Out-Null
                    }
                }

                $Organization = Get-HPEGLOrganization -Name $OrganizationName -ErrorAction Stop | Select-Object -First 1

                if ($Organization.associatedWorkspaceName) {
                    if ($Global:HPEGreenLakeSession.workspace -ne $Organization.associatedWorkspaceName) {
                        Connect-HPEGLWorkspace -Name $Organization.associatedWorkspaceName -NoProgress -ErrorAction Stop -WarningAction SilentlyContinue | Out-Null
                    }
                    $CreateInOrganization = $true
                    Write-Success "Connected to '$($Organization.associatedWorkspaceName)', the management workspace of '$OrganizationName'"
                }
                else {
                    Write-Failure "Organization '$OrganizationName' or its management workspace cannot be found. The workspace will be created standalone, then joined to the organization in STEP 4."
                }
            }
            catch {
                Write-Failure "Cannot reach organization '$OrganizationName': $($_.Exception.Message) The workspace will be created standalone, then joined to the organization in STEP 4."
            }
        }
    }

    try {
        $WorkspaceParams = @{
            Name       = $WorkspaceConfig.Name
            Email      = $WorkspaceConfig.Email
            Street     = $WorkspaceConfig.Street
            City       = $WorkspaceConfig.City
            State      = $WorkspaceConfig.State
            PostalCode = $WorkspaceConfig.PostalCode
            Country    = $WorkspaceConfig.Country
        }
        if ($CreateInOrganization) {
            $WorkspaceParams.InOrganization = $true   # organization workspaces are always standard workspaces: no -Type
            Write-Info "Creating workspace '$($WorkspaceConfig.Name)' in organization '$OrganizationName'..."
        }
        else {
            $WorkspaceParams.Type = $WorkspaceConfig.Type
            Write-Info "Creating workspace: $($WorkspaceConfig.Name)..."
        }

        $WorkspaceTask = New-HPEGLWorkspace @WorkspaceParams

        if ($WorkspaceTask.Status -eq "Complete") {
            if ($CreateInOrganization) {
                Write-Success "Workspace '$($WorkspaceConfig.Name)' created in organization '$OrganizationName' successfully"
            }
            else {
                Write-Success "Workspace '$($WorkspaceConfig.Name)' created successfully"
            }
        }
        else {
            Write-Failure "Workspace creation failed: $($WorkspaceTask.Status) - $($WorkspaceTask.Details)"
            exit 1
        }
    }
    catch {
        Write-Failure "Failed to create workspace: $($_.Exception.Message)"
        exit 1
    }

    # Connect to the new workspace (fast token-only switch, no SSO re-authentication)
    try {
        Write-Info "Connecting to workspace: $($WorkspaceConfig.Name)..."

        # A new workspace can take a few seconds to appear in the user's workspace list: wait for it before connecting
        $listTimeout = 60
        $listElapsed = 0
        do {
            $NewWorkspace = Get-HPEGLWorkspace -Name $WorkspaceConfig.Name -ErrorAction SilentlyContinue -WarningAction SilentlyContinue
            if (-not $NewWorkspace) {
                Start-Sleep -Seconds 5
                $listElapsed += 5
            }
        } until ($NewWorkspace -or $listElapsed -ge $listTimeout)

        Connect-HPEGLWorkspace -Name $WorkspaceConfig.Name -NoProgress -ErrorAction Stop -WarningAction SilentlyContinue | Out-Null
        Write-Success "Connected to workspace '$($WorkspaceConfig.Name)' successfully"
    }
    catch {
        Write-Failure "Failed to connect to workspace: $($_.Exception.Message)"
        exit 1
    }

    # Set workspace icon (optional)
    if ($WorkspaceConfig.Icon) {

        Start-Sleep -Seconds 5  # Wait a few seconds to ensure workspace is fully initialized before setting the icon

        try {
            Write-Info "Setting workspace icon..."
            $IconTask = Set-HPEGLWorkspace -LogoPath $WorkspaceConfig.Icon -ErrorAction Stop
    
            if ($IconTask.Status -eq "Complete") {
                Write-Success "Workspace icon set successfully"
            }
            else {
                Write-Failure "Failed to set workspace icon: $($IconTask.Status) - $($IconTask.Details)"
            }
        }
        catch {
            Write-Failure "Failed to set workspace icon: $($_.Exception.Message)"
        }
    }

    #EndRegion


    # ============================================================================
    #Region - STEP 3: User Provisioning
    # ============================================================================
    Write-SectionHeader "STEP 3: User Provisioning"

    foreach ($AdditionalUser in $AdditionalUsers) {
        try {
            Write-Info "Creating user: $($AdditionalUser.Email)..."
            $UserTask = New-HPEGLUser -Email $AdditionalUser.Email -RoleName $AdditionalUser.Role -SendWelcomeEmail:$AdditionalUser.SendWelcomeEmail
        
            if ($UserTask.Status -eq "Complete") {
                Write-Success "User '$($AdditionalUser.Email)' created with role '$($AdditionalUser.Role)'"
            }
            else {
                Write-Failure "User creation failed: $($UserTask.Status) - $($UserTask.Details)"
                exit 1
            }
        }
        catch {
            Write-Failure "Failed to create user: $($_.Exception.Message)"
            exit 1
        }
    }

    #EndRegion


    # ============================================================================
    #Region - STEP 4: Join organization
    # ============================================================================

    if ($OrganizationName) {

        Write-SectionHeader "STEP 4: Join organization to enable SSO, user groups, or identity governance"

        # Check if workspace is already part of the organization (created inside it in STEP 2)
        if ($Global:HPEGreenLakeSession.organization -eq $OrganizationName) {
            Write-Success "Workspace is already part of '$OrganizationName' organization"
        }
        else {
            try {
                Write-Info "Joining '$OrganizationName' organization..."
                $OrganizationTask = Join-HPEGLOrganization -Name $OrganizationName -ErrorAction Stop
    
                if ($OrganizationTask.Status -eq "Complete") {
                    Write-Success "Joined '$OrganizationName' organization successfully"
                }
                else {
                    Write-Failure "Organization join failed: $($OrganizationTask.Status) - $($OrganizationTask.Details)"
                }
            }
            catch {
                Write-Failure "Failed to join organization: $($_.Exception.Message)"
            }
        }
   
        # Add the organization workspace viewer role to the users if organization join was successful

        foreach ($AdditionalUser in $AdditionalUsers) {
            try {
                Write-Info "Assigning organization workspace viewer role to $($AdditionalUser.Email)..."

                # Wait for the newly created user to propagate into the organization's user directory
                $propagationTimeout = 60
                $propagationElapsed = 0
                do {
                    $userVisible = Get-HPEGLUser -Email $AdditionalUser.Email -ErrorAction SilentlyContinue
                    if (-not $userVisible) {
                        Start-Sleep -Seconds 5
                        $propagationElapsed += 5
                    }
                } until ($userVisible -or $propagationElapsed -ge $propagationTimeout)
            
                $OrgRoleTask2 = Add-HPEGLRoleToUser -RoleName 'Organization workspace viewer' -Email $AdditionalUser.Email
                if ($OrgRoleTask2.Status -eq "Complete") {
                    Write-Success "Organization workspace viewer role assigned to $($AdditionalUser.Email)"
                }
                else {
                    Write-Failure "Failed to assign organization workspace viewer role to $($AdditionalUser.Email): $($OrgRoleTask2.Status) - $($OrgRoleTask2.Details)"
                }
            }
            catch {
                Write-Failure "Failed to assign organization roles: $($_.Exception.Message)"
            }
        }

    }
    else {
        Write-Info "No organization specified. Skipping organization join step."
    }

    # Save workspace session after organization join (captures complete state)
    try {
        if (-not $Global:HPEGreenLakeSession) {
            Write-Failure "Session object not found"
            exit 1
        }
        
        $CurrentWorkspaceSession = Save-HPEGLSession
        Write-Success "Workspace session saved for later restoration"
    }
    catch {
        Write-Failure "Failed to save session: $($_.Exception.Message)"
        Write-Info "This script requires HPECOMCmdlets module version 1.0.23 or higher"
        Write-Info "Update the module using: Update-Module HPECOMCmdlets -Force"
        Write-Info "Or install the latest version: Install-Module HPECOMCmdlets -Force"
        exit 1
    }

    #EndRegion


    # ============================================================================
    #Region - STEP 5: Enable Compute Ops Management Service
    # ============================================================================
    Write-SectionHeader "STEP 5: Enable Compute Ops Management Service"

    try {
        Write-Info "Enabling Compute Ops Management in region: $COMRegion..."
        $ServiceTask = New-HPEGLService -Name "Compute Ops Management" -Region $COMRegion
    
        if ($ServiceTask.Status -eq "Complete") {
            Write-Success "Compute Ops Management service enabled in region '$COMRegion'"
        }
        else {
            Write-Failure "Service creation failed: $($ServiceTask.Status) - $($ServiceTask.Details)"
            exit 1
        }
    }
    catch {
        Write-Failure "Failed to enable service: $($_.Exception.Message)"
        exit 1
    }

    # Assign COM Administrator Roles
    try {
        Write-Info "Assigning COM administrator roles..."
    
        $RoleTask1 = Add-HPEGLRoleToUser -RoleName 'Compute Ops Management administrator' -Email $MyEmail
        if ($RoleTask1.Status -eq "Complete") {
            Write-Success "COM administrator role assigned to $MyEmail"
        }
        else {
            Write-Failure "Failed to assign COM administrator role to $($MyEmail): $($RoleTask1.Status) - $($RoleTask1.Details)"
        }
    
        foreach ($AdditionalUser in $AdditionalUsers) {
            $RoleTask2 = Add-HPEGLRoleToUser -RoleName 'Compute Ops Management administrator' -Email $AdditionalUser.Email
            if ($RoleTask2.Status -eq "Complete") {
                Write-Success "COM administrator role assigned to $($AdditionalUser.Email)"
            }
            else {
                Write-Failure "Failed to assign COM administrator role to $($AdditionalUser.Email): $($RoleTask2.Status) - $($RoleTask2.Details)"
            }
        }
    }
    catch {
        Write-Failure "Failed to assign roles: $($_.Exception.Message)"
        exit 1
    }

    #EndRegion


    # ============================================================================
    #Region - STEP 6: Location Creation
    # ============================================================================
    Write-SectionHeader "STEP 6: Location Creation"

    try {
        Write-Info "Creating location: $($LocationConfig.Name)..."
        $LocationTask = New-HPEGLLocation `
            -Name $LocationConfig.Name `
            -Description $LocationConfig.Description `
            -Street $LocationConfig.Street `
            -City $LocationConfig.City `
            -State $LocationConfig.State `
            -PostalCode $LocationConfig.PostalCode `
            -Country $LocationConfig.Country `
            -PrimaryContactEmail $LocationConfig.PrimaryContactEmail
    
        if ($LocationTask.Status -eq "Complete") {
            Write-Success "Location '$($LocationConfig.Name)' created successfully"
        }
        else {
            Write-Failure "Location creation failed: $($LocationTask.Status) - $($LocationTask.Details)"
            exit 1
        }
    }
    catch {
        Write-Failure "Failed to create location: $($_.Exception.Message)"
        exit 1
    }

    #EndRegion


    # ============================================================================
    #Region - STEP 7: Add Subscriptions and Configure Policies
    # ============================================================================
    Write-SectionHeader "STEP 7: Add Subscriptions and Configure Policies"

    # Add subscription keys
    $SubscriptionFailed = $false
    $SubscriptionSucceeded = $false
    foreach ($SubKey in $SubscriptionKeys) {
        if ($SubKey -match "YOUR-SUBSCRIPTION-KEY") {
            Write-Info "Skipping placeholder subscription key. Please update the configuration with valid keys."
            continue
        }
    
        try {
            Write-Info "Adding subscription key: $($SubKey.Substring(0, [Math]::Min(8, $SubKey.Length)))..."
            $SubTask = New-HPEGLSubscription -SubscriptionKey $SubKey
        
            if ($SubTask.Status -eq "Complete") {
                Write-Success "Subscription key added successfully"
                $SubscriptionSucceeded = $true
            }
            else {
                Write-Failure "Subscription addition failed: $($SubTask.Status) - $($SubTask.Details)"
                $SubscriptionFailed = $true
            }
        }
        catch {
            Write-Failure "Failed to add subscription: $($_.Exception.Message)"
            $SubscriptionFailed = $true
        }
    }

    # If all subscriptions failed, skip remaining steps and go straight to cleanup
    if ($SubscriptionFailed -and -not $SubscriptionSucceeded) {
        Write-Failure "All subscription key(s) failed. Skipping Steps 8-13 and proceeding to cleanup."
        $SkipToCleanup = $true
    }
    else {
        $SkipToCleanup = $false
    }

    # Configure auto-subscription policy
    try {
        Write-Info "Configuring auto-subscription policy to ENHANCED tier..."
        $AutoSubTask = Set-HPEGLDeviceAutoSubscription -ComputeSubscriptionTier ENHANCED
    
        if ($AutoSubTask.Status -eq "Complete") {
            Write-Success "Auto-subscription policy configured to ENHANCED tier"
        }
        else {
            Write-Failure "Failed to configure auto-subscription policy: $($AutoSubTask.Status) - $($AutoSubTask.Details)"
        }
    }
    catch {
        Write-Failure "Failed to configure auto-subscription: $($_.Exception.Message)"
    }

    # Configure auto-reassign subscription policy
    try {
        Write-Info "Enabling auto-reassign subscription policy..."
        $ReassignTask = Set-HPEGLDeviceAutoReassignSubscription -Computes
    
        if ($ReassignTask.Status -eq "Complete") {
            Write-Success "Auto-reassign subscription policy enabled"
        }
        else {
            Write-Failure "Failed to enable auto-reassign subscription policy: $($ReassignTask.Status) - $($ReassignTask.Details)"
        }
    }
    catch {
        Write-Failure "Failed to enable auto-reassign policy: $($_.Exception.Message)"
    }

    #EndRegion


    if (-not $SkipToCleanup) {

    # ============================================================================
    #Region - STEP 8: Server Onboarding
    # ============================================================================
    Write-SectionHeader "STEP 8: Server Onboarding ($($Servers.Count) servers)"

    # NOTE - Onboarding approach
    # This script onboards servers by their iLO IP using Connect-HPEGLDeviceComputeiLOtoCOM with a
    # direct connection (each iLO reaches Compute Ops Management itself). This is the right approach
    # for this script, where the iLO IPs are known up front.
    #
    # If your iLOs sit behind an HPE Secure Gateway, the module also provides a native, gateway-driven
    # batch onboarding path (HPECOMCmdlets v1.0.26+) that discovers every iLO behind the gateway and
    # onboards them in a single job - auto-generating the activation key and updating iLO firmware
    # where required:
    #
    #   $iLO_credential = Get-Credential
    #   Invoke-HPECOMSecureGatewayServerDiscovery -Region $COMRegion -SecureGateway "sg01.lab"
    #   Get-HPECOMSecureGatewayServerDiscovery -Region $COMRegion -SecureGateway "sg01.lab" |
    #       Connect-HPECOMSecureGatewayDiscoveredServer -IloCredential $iLO_credential

    $OnboardedServers = @()
    $ActivationKey = $null

    # Reuse a single valid activation key for all server onboarding operations.
    try {
        $ExistingActivationKey = Get-HPECOMServerActivationKey -Region $COMRegion -Type Direct -ShowValid | Select-Object -First 1
        if ($ExistingActivationKey) {
            $ActivationKey = $ExistingActivationKey.key
            Write-Info "Using existing valid activation key: $ActivationKey"
        }
        else {
            $ActivationKey = New-HPECOMServerActivationKey -Region $COMRegion
            Write-Success "Activation key generated: $ActivationKey"
        }
    }
    catch {
        Write-Failure "Failed to resolve activation key for server onboarding: $($_.Exception.Message)"
    }

    if (-not $ActivationKey) {
        Write-Failure "No activation key available. Skipping server onboarding step."
    }

    # --- Pass 1: Connect all iLOs to COM in parallel ---
    # Each iLO is onboarded in its own thread job. The module and the current GreenLake session
    # are loaded into every job, and per-server progress is shared through a synchronized hashtable.
    $OnboardingResults = [System.Collections.ArrayList]::new()

    if ($ActivationKey -and $Servers.Count -gt 0) {

        $ThrottleLimit = [Math]::Max(1, [Math]::Min($OnboardingThrottleLimit, $Servers.Count))
        $ModulePath = (Get-Module HPECOMCmdlets | Select-Object -First 1).Path
        $SessionGlobals = @{}
        Get-Variable -Scope Global | Where-Object Name -like 'HPE*' | ForEach-Object { $SessionGlobals[$_.Name] = $_.Value }
        $ProgressState = [hashtable]::Synchronized(@{})
        $OnboardingStart = Get-Date

        Write-Info "Connecting $($Servers.Count) iLO(s) to Compute Ops Management in parallel (up to $ThrottleLimit at a time)..."

        $OnboardingJob = {
            param($Server, $iLOPassword, $ActivationKey, $ModulePath, $SessionGlobals, $ProgressState)

            $ErrorActionPreference = 'Stop'
            $Started = Get-Date
            $Result = [pscustomobject]@{
                iLOIP        = $Server.iLOIP
                Model        = $Server.Model
                SerialNumber = $Server.SerialNumber
                Status       = 'Failed'
                Attempts     = 0
                Duration     = [TimeSpan]::Zero
                Details      = $null
                Warnings     = @()
            }

            try {
                $ProgressState[$Server.iLOIP] = @{ Phase = 'Loading HPECOMCmdlets module...'; Started = $Started }
                Import-Module $ModulePath -WarningAction SilentlyContinue
                foreach ($Name in $SessionGlobals.Keys) {
                    Set-Variable -Name $Name -Value $SessionGlobals[$Name] -Scope Global
                }

                $iLOCredential = New-Object System.Management.Automation.PSCredential ($Server.iLOUsername, $iLOPassword)

                # Any failure is retried, as onboarding is safe to repeat: an iLO that is already connected is reported
                # as Complete. This covers transient network/TLS/iLO errors, errors raised after the iLO was connected,
                # and 'ActivationKeyRequired' while a new activation key is still propagating across the COM backend.
                # Failures that a retry cannot fix (credentials, certificates, unsupported iLO, etc.) are not retried.
                $MaxOnboardAttempts = 3
                $OnboardRetryDelaySeconds = 30
                $PermanentFailurePattern = '401|403|Unauthorized|Forbidden|certificate|Only iLO 5|not supported|OneView|different Compute Ops Management'
                $ConnectionTask = $null
                $LastFailure = $null

                for ($OnboardAttempt = 1; $OnboardAttempt -le $MaxOnboardAttempts; $OnboardAttempt++) {

                    $Result.Attempts = $OnboardAttempt
                    $ProgressState[$Server.iLOIP] = @{ Phase = "Connecting iLO to COM (attempt $OnboardAttempt/$MaxOnboardAttempts)..."; Started = $Started }

                    $CmdletWarnings = $null
                    $ConnectionTask = $null
                    $FailureText = $null
                    try {
                        # 6>$null discards the cmdlet's console spinner, which would garble output from concurrent jobs
                        $ConnectionTask = Connect-HPEGLDeviceComputeiLOtoCOM `
                            -iLOCredential $iLOCredential `
                            -IloIP $Server.iLOIP `
                            -ActivationKeyfromCOM $ActivationKey `
                            -SkipCertificateValidation `
                            -RemoveExistingiLOProxySettings `
                            -ConnectionMonitoringTimeoutSeconds 300 `
                            -ResetiLOIfProxyErrorPersists `
                            -WarningVariable CmdletWarnings `
                            -WarningAction SilentlyContinue 6>$null

                        if ($ConnectionTask.Status -eq "Complete") {
                            break
                        }
                        $LastFailure = if ($ConnectionTask) { "$($ConnectionTask.iLOConnectionStatus) - $(if ($ConnectionTask.iLOConnectionDetails) { $ConnectionTask.iLOConnectionDetails } else { $ConnectionTask.Details })" } else { 'No result returned by Connect-HPEGLDeviceComputeiLOtoCOM' }
                        $FailureText = "$LastFailure $($ConnectionTask.Exception)"
                    }
                    catch {
                        $LastFailure = if ($_.Exception.Message) { $_.Exception.Message } else { 'iLO connection to Compute Ops Management failed!' }
                        $FailureText = $LastFailure
                    }
                    finally {
                        if ($CmdletWarnings) { $Result.Warnings += $CmdletWarnings | ForEach-Object { "$_" } }
                    }

                    if ($OnboardAttempt -lt $MaxOnboardAttempts -and $FailureText -notmatch $PermanentFailurePattern) {
                        $ShortFailure = if ($LastFailure.Length -gt 60) { $LastFailure.Substring(0, 60) + '...' } else { $LastFailure }
                        $ProgressState[$Server.iLOIP] = @{ Phase = "Attempt $OnboardAttempt/$MaxOnboardAttempts failed ($ShortFailure), retrying in ${OnboardRetryDelaySeconds}s..."; Started = $Started }
                        Start-Sleep -Seconds $OnboardRetryDelaySeconds
                    }
                    else {
                        break
                    }
                }

                # Prefer the serial number reported by the iLO: it identifies the server in COM
                if ($ConnectionTask.SerialNumber) { $Result.SerialNumber = $ConnectionTask.SerialNumber }

                if ($ConnectionTask.Status -eq "Complete") {
                    $Result.Status = 'Complete'
                    $Result.Details = if ($ConnectionTask.iLOConnectionDetails) { $ConnectionTask.iLOConnectionDetails } else { 'iLO connected to Compute Ops Management' }
                }
                else {
                    $Result.Details = $LastFailure
                }
            }
            catch {
                $Result.Details = if ($_.Exception.Message) { $_.Exception.Message } else { 'iLO connection to Compute Ops Management failed!' }
            }
            finally {
                $Result.Duration = (Get-Date) - $Started
                $ProgressState[$Server.iLOIP] = @{ Phase = 'Done'; Started = $Started }
            }

            $Result
        }

        $Jobs = foreach ($Server in $Servers) {
            $ProgressState[$Server.iLOIP] = @{ Phase = 'Queued'; Started = $null }

            # Each job needs its own copy of the GreenLake session: its web session object is not thread-safe,
            # and concurrent requests through a shared one fail with "An item with the same key has already been added".
            $JobGlobals = $SessionGlobals.Clone()
            $SessionCopy = $Global:HPEGreenLakeSession.Clone()
            if ($SessionCopy) { $JobGlobals['HPEGreenLakeSession'] = $SessionCopy }

            Start-ThreadJob -Name "Onboard-$($Server.iLOIP)" -ThrottleLimit $ThrottleLimit -ScriptBlock $OnboardingJob `
                -ArgumentList $Server, $iLOPasswords[$Server.iLOIP], $ActivationKey, $ModulePath, $JobGlobals, $ProgressState
        }

        $ProgressActivity = "Onboarding $($Jobs.Count) iLO(s) to Compute Ops Management"
        $ReportedJobs = [System.Collections.Generic.HashSet[int]]::new()

        try {
            while ($ReportedJobs.Count -lt $Jobs.Count) {

                for ($i = 0; $i -lt $Jobs.Count; $i++) {
                    $Job = $Jobs[$i]
                    $Server = $Servers[$i]

                    if ($Job.State -in 'Completed', 'Failed', 'Stopped' -and -not $ReportedJobs.Contains($i)) {

                        [void]$ReportedJobs.Add($i)
                        Write-Progress -Id ($i + 1) -ParentId 0 -Activity "iLO $($Server.iLOIP)" -Completed

                        $JobResult = Receive-Job -Job $Job -ErrorAction SilentlyContinue 3>$null 6>$null | Select-Object -Last 1
                        if (-not $JobResult) {
                            $Reason = $Job.ChildJobs[0].JobStateInfo.Reason
                            $JobResult = [pscustomobject]@{
                                iLOIP        = $Server.iLOIP
                                Model        = $Server.Model
                                SerialNumber = $Server.SerialNumber
                                Status       = 'Failed'
                                Attempts     = 0
                                Duration     = (Get-Date) - $OnboardingStart
                                Details      = if ($Reason) { $Reason.Message } else { "Onboarding job ended in state '$($Job.State)' without returning a result" }
                                Warnings     = @()
                            }
                        }
                        [void]$OnboardingResults.Add($JobResult)

                        $Counter = "[{0}/{1}]" -f $ReportedJobs.Count, $Jobs.Count
                        $DurationText = $JobResult.Duration.ToString('mm\:ss')
                        if ($JobResult.Status -eq 'Complete') {
                            Write-Success "$Counter iLO $($JobResult.iLOIP) ($($JobResult.Model)) connected to Compute Ops Management in $DurationText"
                        }
                        else {
                            Write-Failure "$Counter iLO $($JobResult.iLOIP) ($($JobResult.Model)) failed after ${DurationText}: $($JobResult.Details)"
                        }
                    }
                    elseif (-not $ReportedJobs.Contains($i)) {
                        $State = $ProgressState[$Server.iLOIP]
                        if ($State.Started) {
                            $Elapsed = ((Get-Date) - $State.Started).ToString('mm\:ss')
                            Write-Progress -Id ($i + 1) -ParentId 0 -Activity "iLO $($Server.iLOIP) ($($Server.Model))" -Status "[$Elapsed] $($State.Phase)"
                        }
                    }
                }

                $Done = $ReportedJobs.Count
                $Running = @($Servers | Where-Object { $ProgressState[$_.iLOIP].Started -and $ProgressState[$_.iLOIP].Phase -ne 'Done' }).Count
                $Queued = $Jobs.Count - $Done - $Running
                $TotalElapsed = ((Get-Date) - $OnboardingStart).ToString('mm\:ss')
                Write-Progress -Id 0 -Activity $ProgressActivity `
                    -Status "$Done of $($Jobs.Count) completed — $Running running, $Queued queued — elapsed $TotalElapsed" `
                    -PercentComplete ([Math]::Round(($Done / $Jobs.Count) * 100))

                if ($ReportedJobs.Count -lt $Jobs.Count) {
                    Start-Sleep -Seconds 1
                }
            }
        }
        finally {
            # Also runs on Ctrl+C so no background onboarding job is left behind
            Write-Progress -Id 0 -Activity $ProgressActivity -Completed
            $Jobs | Remove-Job -Force -ErrorAction SilentlyContinue
        }

        # Onboarding summary table (in the original server order)
        $SummaryRows = @(foreach ($Server in $Servers) {
            $Row = $OnboardingResults | Where-Object iLOIP -eq $Server.iLOIP | Select-Object -First 1
            [pscustomobject][ordered]@{
                'iLO IP'   = $Row.iLOIP
                'Model'    = $Row.Model
                'Serial'   = $Row.SerialNumber
                'Result'   = if ($Row.Status -eq 'Complete') { 'Connected' } else { 'Failed' }
                'Attempts' = $Row.Attempts
                'Duration' = $Row.Duration.ToString('mm\:ss')
            }
        })
        $Headers = $SummaryRows[0].PSObject.Properties.Name
        $Widths = @{}
        foreach ($Header in $Headers) {
            $Widths[$Header] = (@($Header.Length) + @($SummaryRows | ForEach-Object { "$($_.$Header)".Length }) | Measure-Object -Maximum).Maximum
        }

        Write-Host ""
        Write-Host ('  ' + (($Headers | ForEach-Object { $_.PadRight($Widths[$_]) }) -join '   '))
        Write-Host ('  ' + (($Headers | ForEach-Object { '-' * $Widths[$_] }) -join '   '))
        foreach ($Row in $SummaryRows) {
            $Color = if ($Row.Result -eq 'Connected') { 'Green' } else { 'Red' }
            Write-Host ('  ' + (($Headers | ForEach-Object { "$($Row.$_)".PadRight($Widths[$_]) }) -join '   ')) -ForegroundColor $Color
        }
        Write-Host ""

        foreach ($Result in $OnboardingResults | Where-Object { $_.Warnings }) {
            foreach ($WarningText in $Result.Warnings) { Write-Info "iLO $($Result.iLOIP) warning: $WarningText" }
        }
    }

    $ConnectediLOIPs = @($OnboardingResults | Where-Object Status -eq 'Complete' | ForEach-Object iLOIP)
    $OnboardedServers = @($Servers.iLOIP | Where-Object { $_ -in $ConnectediLOIPs })
    if ($OnboardingResults.Count -gt 0) {
        Write-Info ("{0} of {1} iLO(s) successfully initiated connection to COM in {2} (parallel)" -f $OnboardedServers.Count, $Servers.Count, ((Get-Date) - $OnboardingStart).ToString('hh\:mm\:ss'))
    }
    else {
        Write-Info "$($OnboardedServers.Count) of $($Servers.Count) iLO(s) successfully initiated connection to COM"
    }

    # --- Pass 2: Wait for the onboarded servers to appear as connected in COM ---
    # Servers are matched by serial number and by iLO IP: COM only reports the iLO IP once it has inventoried
    # the iLO, which can happen well after the server shows as connected. iLOs whose onboarding reported an error
    # are watched too, as the connection may still have succeeded (e.g. an error after the iLO was connected).
    $ConnectedIPs = [System.Collections.Generic.HashSet[string]]::new()
    $WatchedServers = @(foreach ($Result in $OnboardingResults) {
            [pscustomobject]@{
                iLOIP        = $Result.iLOIP
                SerialNumber = if ($Result.SerialNumber -and $Result.SerialNumber -ne 'N/A') { $Result.SerialNumber } else { $null }
                Expected     = $Result.Status -eq 'Complete'
            }
        })
    $ExpectedCount = @($WatchedServers | Where-Object Expected).Count

    if ($ExpectedCount -gt 0) {

        # Allow 5 min base (minimum observed connection time) + 1 min per server for variability
        # e.g. 1 server → 6 min, 2 servers → 7 min, 5 servers → 10 min
        $WaitTimeSeconds = 300 + 60 * $ExpectedCount
        $WaitTimeMinutes = [Math]::Round($WaitTimeSeconds / 60, 1)

        Write-Info "Waiting for all $ExpectedCount server(s) to appear as connected in COM (timeout: ${WaitTimeMinutes} min)..."
        $ElapsedSeconds = 0
        $CheckIntervalSeconds = 15
        $ConnectedExpected = 0

        while ($ConnectedExpected -lt $ExpectedCount -and $ElapsedSeconds -lt $WaitTimeSeconds) {
            Start-Sleep -Seconds $CheckIntervalSeconds
            $ElapsedSeconds += $CheckIntervalSeconds

            # Update progress bar
            $PercentComplete = [Math]::Min(100, [Math]::Round(($ElapsedSeconds / $WaitTimeSeconds) * 100))
            $Remaining = $WaitTimeSeconds - $ElapsedSeconds
            Write-Progress -Activity "Waiting for server(s) to appear connected in COM" `
                -Status "$ConnectedExpected of $ExpectedCount connected — ${ElapsedSeconds}s elapsed, ${Remaining}s remaining" `
                -PercentComplete $PercentComplete

            try {
                $COMConnectedServers = @(Get-HPECOMServer -Region $COMRegion | Where-Object { $_.state.connected -eq $true })

                foreach ($Watched in $WatchedServers) {
                    if ($ConnectedIPs.Contains($Watched.iLOIP)) { continue }

                    $Match = $COMConnectedServers | Where-Object {
                        ($Watched.SerialNumber -and $_.hardware.serialNumber -eq $Watched.SerialNumber) -or $_.iLOIPAddress -eq $Watched.iLOIP
                    } | Select-Object -First 1

                    if ($Match) {
                        [void]$ConnectedIPs.Add($Watched.iLOIP)
                        if ($Watched.Expected) {
                            $ConnectedExpected++
                            Write-Success "iLO $($Watched.iLOIP) is now connected in COM ($ConnectedExpected/$ExpectedCount)"
                        }
                        else {
                            Write-Success "iLO $($Watched.iLOIP) is connected in COM despite the error reported during onboarding"
                        }
                    }
                }
            }
            catch {
                Write-Failure "Error checking device connection status (retrying in ${CheckIntervalSeconds}s): $($_.Exception.Message)"
            }
        }

        # Dismiss the progress bar
        Write-Progress -Activity "Waiting for server(s) to appear connected in COM" -Completed

        foreach ($Watched in $WatchedServers | Where-Object { $_.Expected -and -not $ConnectedIPs.Contains($_.iLOIP) }) {
            Write-Info "iLO $($Watched.iLOIP) did not appear as connected within the timeout period — continuing anyway"
        }
    }

    # Include the iLOs that recovered from an onboarding error (kept in the original server order)
    $OnboardedServers = @($Servers.iLOIP | Where-Object { $_ -in $OnboardedServers -or $ConnectedIPs.Contains($_) })


    #EndRegion


    # ============================================================================
    #Region - STEP 9: Device Configuration (Location, Tags, Contacts)
    # ============================================================================

    if ($OnboardedServers.Count -eq 0) {
        Write-Info "No servers were successfully onboarded. Skipping Steps 9-13."
    }
    else {

        Write-SectionHeader "STEP 9: Device Configuration"

        # Get all devices
        $Devices = Get-HPEGLDevice
        Write-Info "Found $($Devices.Count) device(s) in workspace"

        if ($Devices) {
            # Set Location
            try {
                Write-Info "Setting device location to '$($LocationConfig.Name)'..."
                $LocationSetTask = $Devices | Set-HPEGLDeviceLocation -LocationName $LocationConfig.Name
        
                if ($LocationSetTask | Where-Object Status -ne 'Complete') {
                    $failedCount = @($LocationSetTask | Where-Object Status -ne 'Complete').Count
                    Write-Failure "Failed to set location for $failedCount device(s)"
                }
                else {
                    Write-Success "Device location set to '$($LocationConfig.Name)'"
                }
            }
            catch {
                Write-Failure "Failed to set device location: $($_.Exception.Message)"
            }
    
            # Add Tags
            try {
                Write-Info "Adding device tags: $DeviceTags..."
                $TagsTask = $Devices | Add-HPEGLDeviceTagToDevice -Tags $DeviceTags
        
                if ($TagsTask | Where-Object Status -ne 'Complete') {
                    $failedCount = @($TagsTask | Where-Object Status -ne 'Complete').Count
                    Write-Failure "Failed to add tags for $failedCount device(s)"
                }
                else {
                    Write-Success "Device tags added successfully"
                }
            }
            catch {
                Write-Failure "Failed to add device tags: $($_.Exception.Message)"
            }
    
            # Set Service Delivery Contact
            try {
                Write-Info "Setting service delivery contact to $MyEmail..."
                $ContactTask = $Devices | Set-HPEGLDeviceServiceDeliveryContact -Email $MyEmail
        
                if ($ContactTask | Where-Object Status -ne 'Complete') {
                    $failedCount = @($ContactTask | Where-Object Status -ne 'Complete').Count
                    Write-Failure "Failed to set contact for $failedCount device(s)"
                }
                else {
                    Write-Success "Service delivery contact set to $MyEmail"
                }
            }
            catch {
                Write-Failure "Failed to set service delivery contact: $($_.Exception.Message)"
            }
        }

        #EndRegion


        # ============================================================================
        #Region - STEP 10: Create Server Settings
        # ============================================================================
        Write-SectionHeader "STEP 10: Create Server Settings"

        # BIOS Settings
        try {
            Write-Info "Creating BIOS setting: $($SettingsConfig.BiosSettingName)..."
            $BiosTask = New-HPECOMSettingServerBios `
                -Region $COMRegion `
                -Name $SettingsConfig.BiosSettingName `
                -WorkloadProfileName $SettingsConfig.BiosWorkloadProfile `
                -AsrStatus:$SettingsConfig.BiosASREnabled `
                -AsrTimeoutMinutes $SettingsConfig.BiosASRTimeout
    
            if ($BiosTask.Status -eq "Complete") {
                Write-Success "BIOS setting '$($SettingsConfig.BiosSettingName)' created successfully"
            }
            else {
                Write-Failure "BIOS setting creation failed: $($BiosTask.Status) - $($BiosTask.Details)"
            }
        }
        catch {
            Write-Failure "Failed to create BIOS setting: $($_.Exception.Message)"
        }

        # Storage Settings
        try {
            Write-Info "Creating storage setting: $($SettingsConfig.StorageSettingName)..."
    
            # Define storage volumes
            $Volume1 = New-HPECOMSettingServerInternalStorageVolume `
                -RAID RAID5 `
                -DriveTechnology NVME_SSD `
                -IOPerformanceMode ENABLED `
                -ReadCachePolicy OFF `
                -WriteCachePolicy WRITE_THROUGH `
                -SizeinGB 500 `
                -DrivesNumber 3 `
                -SpareDriveNumber 1
    
            $Volume2 = New-HPECOMSettingServerInternalStorageVolume `
                -RAID RAID1 `
                -DriveTechnology SAS_HDD
    
            $StorageTask = New-HPECOMSettingServerInternalStorage `
                -Region $COMRegion `
                -Name $SettingsConfig.StorageSettingName `
                -Volumes $Volume1, $Volume2 `
                -Description $SettingsConfig.StorageDescription
    
            if ($StorageTask.Status -eq "Complete") {
                Write-Success "Storage setting '$($SettingsConfig.StorageSettingName)' created successfully"
            }
            else {
                Write-Failure "Storage setting creation failed: $($StorageTask.Status) - $($StorageTask.Details)"
            }
        }
        catch {
            Write-Failure "Failed to create storage setting: $($_.Exception.Message)"
        }

        # Firmware Settings
        try {
            Write-Info "Creating firmware setting with latest baselines..."
    
            # Get latest firmware baselines for each generation
            $Gen10Baseline = Get-HPECOMFirmwareBaseline -Region $COMRegion -LatestVersion -Generation 10 | Select-Object -ExpandProperty releaseVersion
            $Gen11Baseline = Get-HPECOMFirmwareBaseline -Region $COMRegion -LatestVersion -Generation 11 | Select-Object -ExpandProperty releaseVersion
            $Gen12Baseline = Get-HPECOMFirmwareBaseline -Region $COMRegion -LatestVersion -Generation 12 | Select-Object -ExpandProperty releaseVersion
    
            Write-Info "Gen10: $Gen10Baseline, Gen11: $Gen11Baseline, Gen12: $Gen12Baseline"
    
            $FirmwareTask = New-HPECOMSettingServerFirmware `
                -Region $COMRegion `
                -Name $SettingsConfig.FirmwareSettingName `
                -Description $SettingsConfig.FirmwareDescription `
                -Gen10FirmwareBaselineReleaseVersion $Gen10Baseline `
                -Gen11FirmwareBaselineReleaseVersion $Gen11Baseline `
                -Gen12FirmwareBaselineReleaseVersion $Gen12Baseline
    
            if ($FirmwareTask.Status -eq "Complete") {
                Write-Success "Firmware setting '$($SettingsConfig.FirmwareSettingName)' created with latest baselines"
            }
            else {
                Write-Failure "Firmware setting creation failed: $($FirmwareTask.Status) - $($FirmwareTask.Details)"
            }
        }
        catch {
            Write-Failure "Failed to create firmware setting: $($_.Exception.Message)"
        }

        # iLO Settings
        try {
            Write-Info "Creating iLO setting: $($SettingsConfig.iLOSettingName)..."
            $iLOTask = New-HPECOMSettingiLOSettings `
                -Region $COMRegion `
                -Name $SettingsConfig.iLOSettingName `
                -Description $SettingsConfig.iLODescription `
                -VirtualMedia $SettingsConfig.iLOVirtualMedia `
                -AccountServicePasswordComplexity $SettingsConfig.iLOPasswordComplexity `
                -WebServerSSL $SettingsConfig.iLOWebServerSSL `
                -AcceptThirdPartyFirmwareUpdates $SettingsConfig.iLOThirdPartyFirmware
    
            if ($iLOTask.Status -eq "Complete") {
                Write-Success "iLO setting '$($SettingsConfig.iLOSettingName)' created successfully"
            }
            else {
                Write-Failure "iLO setting creation failed: $($iLOTask.Status) - $($iLOTask.Details)"
            }
        }
        catch {
            Write-Failure "Failed to create iLO setting: $($_.Exception.Message)"
        }

        #EndRegion


        # ============================================================================
        #Region - STEP 11: Create Group and Add Servers
        # ============================================================================
        Write-SectionHeader "STEP 11: Create Group and Add Servers"

        # Create Group
        try {
            Write-Info "Creating group: $($GroupConfig.Name)..."
            $GroupTask = New-HPECOMGroup `
                -Region $COMRegion `
                -Name $GroupConfig.Name `
                -Description $GroupConfig.Description `
                -BiosSettingName $SettingsConfig.BiosSettingName `
                -AutoBiosApplySettingsOnAdd:$GroupConfig.AutoBiosApplyOnAdd `
                -iLOSettingName $SettingsConfig.iLOSettingName `
                -AutoIloApplySettingsOnAdd:$GroupConfig.AutoIloApplyOnAdd `
                -FirmwareSettingName $SettingsConfig.FirmwareSettingName `
                -AutoFirmwareUpdateOnAdd:$GroupConfig.AutoFirmwareUpdateOnAdd `
                -PowerOffServerAfterFirmwareUpdate:$GroupConfig.PowerOffServerAfterFirmwareUpdate `
                -FirmwareDowngrade:$GroupConfig.FirmwareDowngradeAllowed `
                -StorageSettingName $SettingsConfig.StorageSettingName `
                -AutoStorageVolumeCreationOnAdd:$GroupConfig.AutoStorageVolumeCreationOnAdd `
                -AutoStorageVolumeDeletionOnAdd:$GroupConfig.AutoStorageVolumeDeletionOnAdd `
                -TagUsedForAutoAddServer $GroupConfig.TagUsedForAutoAddServer
    
            if ($GroupTask.Status -eq "Complete") {
                Write-Success "Group '$($GroupConfig.Name)' created successfully with server settings applied (BIOS, iLO, Firmware and Storage settings) and group policies"
            }
            else {
                Write-Failure "Group creation failed: $($GroupTask.Status) - $($GroupTask.Details)"
            }
        }
        catch {
            Write-Failure "Failed to create group: $($_.Exception.Message)"
        }

        # Add servers to group
        try {
            Write-Info "Adding servers to group '$($GroupConfig.Name)'..."
            $COMServers = Get-HPECOMServer -Region $COMRegion
    
            if ($COMServers) {
                $AddServerTask = $COMServers | Add-HPECOMServerToGroup -GroupName $GroupConfig.Name
        
                foreach ($Task in $AddServerTask) {
                    $ServerObj = $COMServers | Where-Object { $_.hardware.serialNumber -eq $Task.SerialNumber }
                    $iLOIP = if ($ServerObj) { $ServerObj.iLOIPAddress } else { "N/A" }
                    if ($Task.Status -eq 'Complete') {
                        Write-Success "Server added to group '$($GroupConfig.Name)' — Serial: $($Task.SerialNumber), iLO IP: $iLOIP"
                    }
                    else {
                        Write-Failure "Failed to add server to group '$($GroupConfig.Name)' — Serial: $($Task.SerialNumber), iLO IP: $iLOIP — $($Task.Status): $($Task.Details)"
                    }
                }
            }
            else {
                Write-Info "No servers found in COM to add to group"
            }
        }
        catch {
            Write-Failure "Failed to add servers to group: $($_.Exception.Message)"
        }

        #EndRegion


        # ============================================================================
        #Region - STEP 12: Enable Email Notifications
        # ============================================================================
        Write-SectionHeader "STEP 12: Enable Email Notifications"

        try {
            Write-Info "Enabling email notification policies..."
            $EmailTask = Enable-HPECOMEmailNotificationPolicy `
                -Region $COMRegion `
                -DailySummary:$EmailNotifications.DailySummary `
                -ServiceEventAndCriticalAndWarningIssues:$EmailNotifications.ServiceEventAndCriticalAndWarning
    
            if ($EmailTask.Status -eq "Complete") {
                Write-Success "Email notification policies enabled successfully"
            }
            else {
                Write-Failure "Failed to enable email notification policies: $($EmailTask.Status) - $($EmailTask.Details)"
            }
        }
        catch {
            Write-Failure "Failed to enable email notifications: $($_.Exception.Message)"
        }
        #EndRegion


        # ============================================================================
        #Region - STEP 13: Schedule Firmware Update
        # ============================================================================
        Write-SectionHeader "STEP 13: Schedule Firmware Update"

        try {
            $UpdateDate = (Get-Date).AddDays($FirmwareUpdateInDays)
            Write-Info "Scheduling firmware update for group '$($GroupConfig.Name)' on $($UpdateDate.ToString('g'))..."
    
            $FirmwareUpdateTask = Update-HPECOMGroupServerFirmware `
                -Region $COMRegion `
                -GroupName $GroupConfig.Name `
                -AllowFirmwareDowngrade:$GroupConfig.FirmwareDowngradeAllowed `
                -InstallHPEDriversAndSoftware `
                -ScheduleTime $UpdateDate
    
            if ($FirmwareUpdateTask.NextStartAt) {
                Write-Success "Firmware update scheduled for $([datetime]::Parse($FirmwareUpdateTask.NextStartAt).ToString('g'))"
            }
            else {
                Write-Failure "Firmware update scheduling failed: no scheduled time returned"
            }
        }
        catch {
            Write-Failure "Failed to schedule firmware update: $($_.Exception.Message)"
        }

        #EndRegion

    } # end if ($OnboardedServers.Count -gt 0) — Steps 9-13

    # ============================================================================
    #Region - COMPLETION SUMMARY
    # ============================================================================
    $EndTime = Get-Date
    $Duration = $EndTime - $StartTime

    Write-SectionHeader "AUTOMATION COMPLETED"
    Write-Success "Zero Touch Automation workflow completed!"
    Write-Info "Workspace: $($WorkspaceConfig.Name)"
    Write-Info "Region: $COMRegion"
    Write-Info "Servers Onboarded: $($OnboardedServers.Count)"
    Write-Info "Duration: $($Duration.ToString('hh\:mm\:ss'))"
    Write-Info "Completed at: $($EndTime.ToString('g'))"

    Write-Host "`nNext Steps:" -ForegroundColor Cyan
    Write-Host "  1. Log in to HPE GreenLake portal to verify workspace and server configuration" -ForegroundColor White
    Write-Host "  2. Review server settings and adjust as needed for your environment" -ForegroundColor White
    Write-Host "  3. Monitor firmware update schedule and server health" -ForegroundColor White
    Write-Host "  4. Configure additional automation workflows as required" -ForegroundColor White

    #EndRegion

    } # end if (-not $SkipToCleanup)
}

# ============================================================================
#Region - OPTIONAL: CLEANUP ENVIRONMENT
# ============================================================================

if (-not $OnlyProvision) {

    Write-Host "`n" -ForegroundColor White
    
    if (-not $OnlyCleanup) {
        Write-SectionHeader "OPTIONAL CLEANUP"
        Write-Info "You can clean up the environment now (removes workspace and all resources) or keep it active for testing and exploration. To clean up later, run the script with the parameters: -WorkspaceName $($WorkspaceConfig.Name) -OnlyCleanup"
        Write-Host "`n" -ForegroundColor White

        do {
            $CleanupResponse = Read-Host "Do you want to clean up the environment now? (Y/N)"
            if ($CleanupResponse -notmatch '^[YyNn]$') {
                Write-Host "Invalid input. Please enter Y or N." -ForegroundColor Yellow
            }
        } while ($CleanupResponse -notmatch '^[YyNn]$')
    }
    else {
        $CleanupResponse = 'Y'
    }

    if ($CleanupResponse -eq 'Y') {
        Write-SectionHeader "ENVIRONMENT CLEANUP"
        $CleanupStartTime = Get-Date
        $CleanupErrors = @()
    
        Write-Info "Starting cleanup process for workspace: $($WorkspaceConfig.Name)"

        if ($CurrentWorkspaceSession -and $CurrentWorkspaceSession.IsValid -and $CurrentWorkspaceSession.username -eq $MyEmail -and $CurrentWorkspaceSession.workspace -eq $WorkspaceConfig.Name) {
            Write-Success "Workspace session is still valid, proceeding with cleanup..."
        }
        elseif ($Global:HPEGreenLakeSession -and $Global:HPEGreenLakeSession.IsValid -and $Global:HPEGreenLakeSession.username -eq $MyEmail -and $Global:HPEGreenLakeSession.workspace -eq $WorkspaceConfig.Name) {
            Write-Success "Global session is still valid, using it for cleanup..."
            $CurrentWorkspaceSession = Save-HPEGLSession
        }
        else {
            Write-Info "No valid session available, reconnecting to workspace for cleanup..."
         
            if (-not $UseSSOAuth -and -not $Credential) {
                $Credential = Get-Credential -UserName $MyEmail -Message "Enter your HPE GreenLake credentials"
            }

            try {
                if ($UseSSOAuth) {
                    Connect-HPEGL -PasswordlessSSOEmail $MyEmail -Workspace $WorkspaceConfig.Name -NoProgress -ErrorAction Stop -WarningAction SilentlyContinue -RemoveExistingCredentials | Out-Null
                }
                else {
                    Connect-HPEGL -Credential $Credential -Workspace $WorkspaceConfig.Name -NoProgress -ErrorAction Stop -WarningAction SilentlyContinue -RemoveExistingCredentials | Out-Null
                }
                $CurrentWorkspaceSession = Save-HPEGLSession
                Write-Success "Connected to workspace '$($WorkspaceConfig.Name)' for cleanup"
            }
            catch {
                Write-Failure "Failed to connect to workspace '$($WorkspaceConfig.Name)' for cleanup: $($_.Exception.Message)"
                $CleanupErrors += "Workspace connection: $($_.Exception.Message)"
            }
        }

        # Get devices before any cleanup
        $DevicesBeforeCleanup = $null
        $deviceRetrievalSucceeded = $false
        try {
            $DevicesBeforeCleanup = Get-HPEGLDevice
            $deviceRetrievalSucceeded = $true
            if ($DevicesBeforeCleanup) {
                Write-Info "Found $($DevicesBeforeCleanup.Count) device(s) in workspace"
            }
        }
        catch {
            Write-Failure "Error getting devices: $($_.Exception.Message)"
            $CleanupErrors += "Device retrieval: $($_.Exception.Message)"
        }
    
        # Record the iLO of every server managed in Compute Ops Management, before devices are removed
        # from the service (they are no longer listed in COM afterwards). The server list is not needed:
        # credentials come from it when the iLO is listed there, otherwise the shared iLO password is used.
        $iLOsToDisconnect = @()
        try {
            $COMServersBeforeCleanup = @(Get-HPECOMServer -Region $COMRegion | Where-Object { $_.iLOIPAddress })
            $iLOsToDisconnect = @(foreach ($COMServer in $COMServersBeforeCleanup) {
                    $ConfiguredServer = $Servers | Where-Object { $_.iLOIP -eq $COMServer.iLOIPAddress } | Select-Object -First 1
                    [pscustomobject]@{
                        iLOIP       = $COMServer.iLOIPAddress
                        iLOUsername = if ($ConfiguredServer.iLOUsername) { $ConfiguredServer.iLOUsername } else { 'Administrator' }
                        Password    = if ($iLOPasswords[$COMServer.iLOIPAddress]) { $iLOPasswords[$COMServer.iLOIPAddress] } else { Get-SharediLOPassword }
                    }
                })
            Write-Info "Found $($iLOsToDisconnect.Count) server iLO(s) to disconnect from Compute Ops Management"
        }
        catch {
            Write-Failure "Error getting servers from Compute Ops Management: $($_.Exception.Message)"
            $CleanupErrors += "COM server retrieval: $($_.Exception.Message)"
        }

        # Remove device assignments from service
        try {
            Write-Info "Removing device assignments from service..."
            $Devices = $DevicesBeforeCleanup
            if ($Devices) {
                $DeviceAssigned = $Devices | Where-Object { $_.assignedState -ne "UNASSIGNED" }
                if ($DeviceAssigned) {
                    $DeviceAssigned | Remove-HPEGLDeviceFromService | Out-Null
                    Write-Success "Device(s) removed from service"
                }
                else {
                    Write-Info "No devices assigned to services"
                }
            }
            else {
                Write-Info "No devices found in workspace to remove from service"
            }
        }
        catch {
            Write-Failure "Error removing device assignments: $($_.Exception.Message)"
            $CleanupErrors += "Device removal: $($_.Exception.Message)"
        }
    
        # Disconnect iLOs from COM (in parallel, using the same concurrency limit as onboarding)
        # The COM connection is always disabled on the iLO itself through Redfish: once the servers are removed
        # from the service, iLOs report 'Disabled by HPE Compute Ops Management' but remain enabled for COM.
        try {
            if ($iLOsToDisconnect.Count -gt 0) {
                $DisconnectThrottleLimit = [Math]::Max(1, [Math]::Min($OnboardingThrottleLimit, $iLOsToDisconnect.Count))
                Write-Info "Disconnecting $($iLOsToDisconnect.Count) iLO(s) from Compute Ops Management in parallel (up to $DisconnectThrottleLimit at a time)..."
                $DisconnectProcessed = 0

                $iLOsToDisconnect | ForEach-Object -ThrottleLimit $DisconnectThrottleLimit -Parallel {
                    $Server = $_
                    $Result = [pscustomobject]@{ iLOIP = $Server.iLOIP; Outcome = 'Failed'; Details = $null; Attempts = 0 }
                    $iLOBaseURL = "https://$($Server.iLOIP)"
                    $MaxAttempts = 3

                    # Network and iLO-side errors are retried; definitive client errors (e.g. 401 bad credentials) are not
                    for ($Attempt = 1; $Attempt -le $MaxAttempts; $Attempt++) {
                        $Result.Attempts = $Attempt
                        $Result.Outcome = 'Failed'
                        $Result.Details = $null
                        $SessionUrl = $null
                        $Headers = $null
                        $StatusCode = $null

                        try {
                            # Open a Redfish session on the iLO
                            $LoginBody = @{ UserName = $Server.iLOUsername; Password = [System.Net.NetworkCredential]::new('', $Server.Password).Password } | ConvertTo-Json
                            $Login = Invoke-WebRequest -Method POST -Uri "$iLOBaseURL/redfish/v1/SessionService/Sessions/" -Body $LoginBody -ContentType 'application/json' -SkipCertificateCheck -ErrorAction Stop
                            $LoginBody = $null
                            $Token = @($Login.Headers['X-Auth-Token'])[0]
                            if (-not $Token) { throw "No session token returned by the iLO" }
                            $Headers = @{ 'X-Auth-Token' = $Token }
                            $Location = @($Login.Headers['Location'])[0]
                            $SessionUrl = if ($Location -match '^https?://') { $Location } elseif ($Location) { $iLOBaseURL + $Location } else { $null }

                            $GetCloudConnect = { (Invoke-RestMethod -Uri "$iLOBaseURL/redfish/v1/Managers/1/" -Headers $Headers -SkipCertificateCheck -ErrorAction Stop).Oem.Hpe.CloudConnect }
                            $Before = & $GetCloudConnect
                            $BeforeText = (@($Before.CloudConnectStatus, $Before.FailReason) | Where-Object { $_ }) -join ', '

                            try {
                                Invoke-RestMethod -Method POST -Uri "$iLOBaseURL/redfish/v1/Managers/1/Actions/Oem/Hpe/HpeiLO.DisableCloudConnect/" -Headers $Headers -Body '{}' -ContentType 'application/json' -SkipCertificateCheck -ErrorAction Stop | Out-Null

                                # Wait (up to ~30s) for the iLO to leave the connected states
                                $Checks = 0
                                do {
                                    Start-Sleep -Seconds 3
                                    $Checks++
                                    $After = & $GetCloudConnect
                                } while ($After.CloudConnectStatus -in 'Connected', 'ConnectionInProgress' -and $Checks -lt 10)

                                if ($After.CloudConnectStatus -in 'Connected', 'ConnectionInProgress') {
                                    $Result.Details = "COM connection still reported as '$($After.CloudConnectStatus)' after disabling (was: $BeforeText)"
                                }
                                else {
                                    $Result.Outcome = 'Disconnected'
                                    $Result.Details = "was: $BeforeText"
                                }
                            }
                            catch {
                                if ($_.Exception.Response) { $StatusCode = [int]$_.Exception.Response.StatusCode }
                                # The iLO can refuse to disable a connection that is not enabled at all
                                if ($Before.CloudConnectStatus -eq 'NotEnabled' -and $Before.FailReason -ne 'DisabledByCOM') {
                                    $Result.Outcome = 'AlreadyDisconnected'
                                }
                                else {
                                    $Result.Details = "Failed to disable the COM connection (was: $BeforeText): $($_.Exception.Message)"
                                }
                            }
                        }
                        catch {
                            if ($_.Exception.Response) { $StatusCode = [int]$_.Exception.Response.StatusCode }
                            $Result.Details = if ($_.Exception.Message) { $_.Exception.Message } else { "iLO disconnect failed!" }
                        }
                        finally {
                            if ($SessionUrl -and $Headers) {
                                Invoke-RestMethod -Method DELETE -Uri $SessionUrl -Headers $Headers -SkipCertificateCheck -ErrorAction SilentlyContinue | Out-Null
                            }
                        }

                        if ($Result.Outcome -ne 'Failed' -or ($StatusCode -ge 400 -and $StatusCode -lt 500) -or $Attempt -eq $MaxAttempts) { break }
                        Start-Sleep -Seconds 10
                    }

                    $Result
                } | ForEach-Object {
                    # Results arrive as each iLO finishes and are reported immediately
                    $Disconnect = $_
                    $DisconnectProcessed++
                    $Counter = "[{0}/{1}]" -f $DisconnectProcessed, $iLOsToDisconnect.Count
                    switch ($Disconnect.Outcome) {
                        'Disconnected'        { Write-Success "$Counter iLO $($Disconnect.iLOIP) disconnected from COM ($($Disconnect.Details))$(if ($Disconnect.Attempts -gt 1) { " after $($Disconnect.Attempts) attempts" })" }
                        'AlreadyDisconnected' { Write-Info "$Counter iLO $($Disconnect.iLOIP) is already disconnected from COM" }
                        default {
                            Write-Failure "$Counter Error disconnecting iLO $($Disconnect.iLOIP)$(if ($Disconnect.Attempts -gt 1) { " (after $($Disconnect.Attempts) attempts)" }): $($Disconnect.Details)"
                            $CleanupErrors += "iLO disconnect ($($Disconnect.iLOIP)): $($Disconnect.Details)"
                        }
                    }
                }
            }
            else {
                Write-Info "No servers found in Compute Ops Management - no iLO to disconnect"
            }
        }
        catch {
            Write-Failure "Error in iLO disconnect process: $($_.Exception.Message)"
            $CleanupErrors += "iLO operations: $($_.Exception.Message)"
        }
    
        # Remove COM service
        try {
            Write-Info "Removing Compute Ops Management service..."
            $Service = Get-HPEGLService -Name "Compute Ops Management" -ShowProvisioned -Region $COMRegion
            if ($Service) {
                $Service | Remove-HPEGLService -Force | Out-Null
                Write-Success "Compute Ops Management service removed from region '$COMRegion'"
                # Wait for service removal to propagate before removing subscriptions
                Write-Info "Waiting for service removal to propagate..."
                Start-Sleep -Seconds 10
            }
            else {
                Write-Info "No COM service to remove"
            }
        }
        catch {
            Write-Failure "Error removing service: $($_.Exception.Message)"
            $CleanupErrors += "Service removal: $($_.Exception.Message)"
        }
    
        # Remove subscriptions (must be after COM service removal to release consumed quantities)
        try {
            Write-Info "Removing subscription(s)..."
            $Subscriptions = Get-HPEGLSubscription
            if ($Subscriptions) {
                $Subscriptions | Remove-HPEGLSubscription | Out-Null
                Write-Success "Subscription(s) removed"
            }
            else {
                Write-Info "No subscriptions to remove"
            }
        }
        catch {
            Write-Failure "Error removing subscriptions: $($_.Exception.Message)"
            $CleanupErrors += "Subscription removal: $($_.Exception.Message)"
        }
    
        # Remove additional user
        try {
            Write-Info "Removing additional user..."
            $Users = Get-HPEGLUser | Where-Object { $_.userName -ne $MyEmail }
            if ($Users) {
                $ListOfUsers = $Users.email -join ", "
                $Users | Remove-HPEGLUser | Out-Null
                Write-Success "Additional user(s) removed: $ListOfUsers"
            }
            else {
                Write-Info "No additional users to remove"
            }
        }
        catch {
            Write-Failure "Error removing users: $($_.Exception.Message)"
            $CleanupErrors += "User removal: $($_.Exception.Message)"
        }
    
        $allDevicesMoved = $false
        # Move devices to parking lot workspace (if configured and devices exist)
        if ($DevicesBeforeCleanup -and $DevicesBeforeCleanup.Count -gt 0) {
            if ($ParkingLotWorkspace) {
                try {
                    Write-Info "Moving $($DevicesBeforeCleanup.Count) device(s) to parking lot workspace '$ParkingLotWorkspace'..."
                
                    # Ensure credentials are available for parking lot connection
                    if (-not $UseSSOAuth -and -not $Credential) {
                        $Credential = Get-Credential -UserName $MyEmail -Message "Enter your HPE GreenLake credentials"
                    }

                    # Connect to parking lot workspace
                    if ($UseSSOAuth) {
                        Connect-HPEGL -PasswordlessSSOEmail $MyEmail -Workspace $ParkingLotWorkspace -NoProgress -WarningAction SilentlyContinue -ErrorAction Stop -RemoveExistingCredentials | Out-Null
                    }
                    else {
                        Connect-HPEGL -Credential $Credential -Workspace $ParkingLotWorkspace -NoProgress -WarningAction SilentlyContinue -ErrorAction Stop -RemoveExistingCredentials | Out-Null
                    }
                    Write-Success "Connected to parking lot workspace '$ParkingLotWorkspace'"

                    # One batched call: the cmdlet reads the device list once and adds all devices in a single request
                    $deviceMoveFailures = 0
                    $MoveResults = @($DevicesBeforeCleanup | Select-Object serialNumber, partNumber | Add-HPEGLDeviceCompute)
                    foreach ($MoveResult in $MoveResults) {
                        $iLOIP = if ($COMServers) { ($COMServers | Where-Object { $_.hardware.serialNumber -eq $MoveResult.SerialNumber }).iLOIPAddress } else { $null }
                        $iLOMsg = if ($iLOIP) { " with iLO IP $iLOIP" } else { "" }
                        switch ($MoveResult.Status) {
                            'Complete' { Write-Success "Device '$($MoveResult.SerialNumber)'$iLOMsg moved to parking lot" }
                            'Warning'  { Write-Info "Device '$($MoveResult.SerialNumber)'$iLOMsg is already in the parking lot workspace" }
                            default {
                                $MoveError = if ($MoveResult.Details.Error) { $MoveResult.Details.Error } else { "Device cannot be added to the parking lot workspace!" }
                                Write-Failure "Error moving device '$($MoveResult.SerialNumber)': $MoveError"
                                $CleanupErrors += "Device move ($($MoveResult.SerialNumber)): $MoveError"
                                $deviceMoveFailures++
                            }
                        }
                    }
                    if ($MoveResults.Count -lt $DevicesBeforeCleanup.Count) { $deviceMoveFailures++ }
                    # Wait for device moves to propagate
                    Write-Info "Waiting for device moves to propagate..."
                    Start-Sleep -Seconds 10
                    $allDevicesMoved = $deviceMoveFailures -eq 0
                }
                catch {
                    Write-Failure "Error moving devices to parking lot: $($_.Exception.Message)"
                    $CleanupErrors += "Parking lot move: $($_.Exception.Message)"
                }
            }
            else {
                # No parking lot configured — permanently remove devices from the workspace
                try {
                    Write-Info "No parking lot workspace configured. Permanently removing $($DevicesBeforeCleanup.Count) device(s) from workspace..."
                    # One batched call: the cmdlet reads the device list once and removes all devices in a single request
                    $deviceRemoveFailures = 0
                    $RemoveResults = @($DevicesBeforeCleanup.serialNumber | Remove-HPEGLDevice -Force)
                    foreach ($RemoveResult in $RemoveResults) {
                        switch ($RemoveResult.Status) {
                            'Complete' { Write-Success "Device '$($RemoveResult.SerialNumber)' permanently removed from workspace" }
                            'Warning'  { Write-Info "Device '$($RemoveResult.SerialNumber)' is no longer in the workspace" }
                            default {
                                $RemoveError = if ($RemoveResult.Details) { $RemoveResult.Details } else { "Device cannot be removed from the workspace!" }
                                Write-Failure "Error removing device '$($RemoveResult.SerialNumber)': $RemoveError"
                                $CleanupErrors += "Device removal ($($RemoveResult.SerialNumber)): $RemoveError"
                                $deviceRemoveFailures++
                            }
                        }
                    }
                    if ($RemoveResults.Count -lt $DevicesBeforeCleanup.Count) { $deviceRemoveFailures++ }                    $allDevicesMoved = $deviceRemoveFailures -eq 0
                }
                catch {
                    Write-Failure "Error removing devices: $($_.Exception.Message)"
                    $CleanupErrors += "Device removal: $($_.Exception.Message)"
                }
            }
        }
    
        # Delete workspace (only if no devices present, or all devices were successfully moved to parking lot)
        # Also skip if device retrieval failed (unknown state — safer to not delete)
        $CanDeleteWorkspace = $deviceRetrievalSucceeded -and ((-not $DevicesBeforeCleanup) -or $allDevicesMoved)
    
        if ($CanDeleteWorkspace) {
            try {
                # Restore the original workspace session for deletion.
                # Try Restore-HPEGLSession first (fast, no re-authentication);
                # fall back to Connect-HPEGL only if the saved session is no longer valid.
                if ($CurrentWorkspaceSession) {
                    try {
                        Write-Info "Restoring workspace session for '$($WorkspaceConfig.Name)'..."
                        Restore-HPEGLSession -Session $CurrentWorkspaceSession -ErrorAction Stop
                        Write-Success "Workspace session restored for '$($WorkspaceConfig.Name)'"
                    }
                    catch {
                        Write-Info "Session restore failed, reconnecting to workspace '$($WorkspaceConfig.Name)'..."
                        if ($UseSSOAuth) { Connect-HPEGL -PasswordlessSSOEmail $MyEmail -Workspace $WorkspaceConfig.Name -NoProgress -ErrorAction Stop -WarningAction SilentlyContinue -RemoveExistingCredentials | Out-Null }
                        else { Connect-HPEGL -Credential $Credential -Workspace $WorkspaceConfig.Name -NoProgress -ErrorAction Stop -WarningAction SilentlyContinue -RemoveExistingCredentials | Out-Null }
                        Write-Success "Reconnected to workspace '$($WorkspaceConfig.Name)'"
                    }
                }
                else {
                    Write-Info "Reconnecting to workspace '$($WorkspaceConfig.Name)'..."
                    if ($UseSSOAuth) { Connect-HPEGL -PasswordlessSSOEmail $MyEmail -Workspace $WorkspaceConfig.Name -NoProgress -ErrorAction Stop -WarningAction SilentlyContinue -RemoveExistingCredentials | Out-Null }
                    else { Connect-HPEGL -Credential $Credential -Workspace $WorkspaceConfig.Name -NoProgress -ErrorAction Stop -WarningAction SilentlyContinue -RemoveExistingCredentials | Out-Null }
                    Write-Success "Reconnected to workspace '$($WorkspaceConfig.Name)'"
                }
                
                # Validate workspace deletion prerequisites
                Write-Info "Validating workspace deletion prerequisites..."
                $ValidationResult = Remove-HPEGLWorkspace -ValidatePrerequisites
                
                if ($ValidationResult.CanBeDeleted) {
                    Write-Success "Workspace is clean and ready for deletion"
                }
                else {
                    Write-Failure "Workspace cannot be deleted - $($ValidationResult.BlockingResources.Count) issue(s) found:"
                    foreach ($issue in $ValidationResult.BlockingResources) {
                        Write-Host "  • $issue" -ForegroundColor Yellow
                        $CleanupErrors += $issue
                    }
                    $CanDeleteWorkspace = $false
                }
            }
            catch {
                Write-Failure "Error during pre-deletion validation: $($_.Exception.Message)"
                $CleanupErrors += "Pre-deletion validation: $($_.Exception.Message)"
                $CanDeleteWorkspace = $false
            }
        }
        
        if ($CanDeleteWorkspace) {
            try {
                Write-Info "Deleting workspace '$($WorkspaceConfig.Name)'..."
            
                # Retry workspace deletion up to 3 times
                $maxRetries = 3
                $retryCount = 0
                $RemoveResult = $null
                $deletionSuccess = $false
            
                while ($retryCount -lt $maxRetries -and -not $deletionSuccess) {
                    $retryCount++
                    try {
                        if ($retryCount -gt 1) {
                            Write-Info "Deletion attempt $retryCount of $maxRetries..."
                            Start-Sleep -Seconds 10
                        }
                    
                        $RemoveResult = Remove-HPEGLWorkspace -Force
                    
                        if ($RemoveResult.status -eq "Complete") {
                            Write-Success "Workspace '$($WorkspaceConfig.Name)' deleted successfully"
                            $deletionSuccess = $true
                        }
                        else {
                            Write-Failure "Workspace deletion returned unexpected status: $($RemoveResult.status)"
                            Write-Info "Details: $($RemoveResult.Details)"
                            
                            if ($retryCount -lt $maxRetries) {
                                Write-Info "Retrying workspace deletion..."
                            }
                            else {
                                $CleanupErrors += "Workspace deletion status after $maxRetries attempts: $($RemoveResult.status) - $($RemoveResult.Details)"
                            }
                        }
                    }
                    catch {
                        Write-Failure "Deletion attempt $retryCount failed: $($_.Exception.Message)"
                        
                        if ($retryCount -lt $maxRetries) {
                            Write-Info "Retrying workspace deletion..."
                        }
                        else {
                            $CleanupErrors += "Workspace deletion: $($_.Exception.Message)"
                        }
                    }
                }
            
                if (-not $deletionSuccess -and $retryCount -eq $maxRetries) {
                    Write-Failure "Workspace deletion failed after $maxRetries attempts"
                }
            }
            catch {
                Write-Failure "Error deleting workspace: $($_.Exception.Message)"
                $CleanupErrors += "Workspace deletion: $($_.Exception.Message)"
            }
        }
        else {
            Write-Info "Workspace deletion skipped due to errors during device cleanup"
        }

    
        # Cleanup completion summary
        $CleanupEndTime = Get-Date
        $CleanupDuration = $CleanupEndTime - $CleanupStartTime
    
        Write-SectionHeader "CLEANUP COMPLETED"
    
        if ($CleanupErrors.Count -eq 0) {
            Write-Success "Environment cleanup completed successfully!"
        }
        else {
            Write-Failure "Cleanup completed with $($CleanupErrors.Count) error(s)"
            Write-Host "`nCleanup Errors:" -ForegroundColor Yellow
            foreach ($cleanupError in $CleanupErrors) {
                Write-Host "  • $cleanupError" -ForegroundColor Yellow
            }
        }
    
        Write-Info "Workspace: $($WorkspaceConfig.Name)"
        Write-Info "Cleanup Duration: $($CleanupDuration.ToString('hh\:mm\:ss'))"
        Write-Info "Completed at: $($CleanupEndTime.ToString('g'))"
        # Calculate total active script duration (excluding user prompt wait time)
        if ($Duration) {
            $TotalActiveDuration = $Duration + $CleanupDuration
            Write-Info "Total Script Duration (Provisioning + Cleanup): $($TotalActiveDuration.ToString('hh\:mm\:ss'))"
        }
    }
    else {
        Write-Host "`nCleanup skipped. Workspace '$($WorkspaceConfig.Name)' remains active." -ForegroundColor Cyan
    }

    Write-Host "`n" -ForegroundColor White
}
#EndRegion 

