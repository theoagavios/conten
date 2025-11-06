<#
PowerShell script to create a kind cluster, install ingress-nginx and cert-manager,
apply manifests, and update Windows hosts file.

Run PowerShell as Administrator.
#>

# Helper: exit on error
function Check-LastExit($msg) {
    if ($LASTEXITCODE -ne 0) {
        Write-Error "$msg (exit $LASTEXITCODE)"
        exit $LASTEXITCODE
    }
}

Write-Host "Starting TP S4 deploy (kind)" -ForegroundColor Cyan

# 1) Check required tools
$tools = @('kind','kubectl','docker')
foreach ($t in $tools) {
    if (-not (Get-Command $t -ErrorAction SilentlyContinue)) {
        Write-Warning "$t not found in PATH. Please install it before running this script."
    } else {
        Write-Host "$t detected: $(Get-Command $t)." -ForegroundColor Green
    }
}

# 2) Create kind cluster (recreate if exists)
$clusterName = 'tp-s4'
Write-Host "Deleting existing kind cluster '$clusterName' if present..." -ForegroundColor Yellow
& kind delete cluster --name $clusterName
# ignore errors

Write-Host "Creating kind cluster '$clusterName'..." -ForegroundColor Cyan
& kind create cluster --name $clusterName --config kind\kind-config.yaml
Check-LastExit 'Failed to create kind cluster'

# 3) Wait for cluster nodes ready
Write-Host "Waiting for nodes to be Ready..." -ForegroundColor Cyan
Start-Sleep -Seconds 5
& kubectl wait --for=condition=Ready nodes --all --timeout=120s
Check-LastExit 'Nodes not ready in time'

# 4) Install Ingress NGINX controller (provider/kind manifest)
Write-Host "Installing Ingress NGINX (provider: kind)..." -ForegroundColor Cyan
& kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml
Check-LastExit 'Failed to install ingress-nginx'
Write-Host "Waiting for ingress-nginx controller to be Ready..." -ForegroundColor Cyan
& kubectl -n ingress-nginx wait --for=condition=Ready pod -l app.kubernetes.io/component=controller --timeout=180s
# ignore exit code here

# 5) Install cert-manager
Write-Host "Installing cert-manager..." -ForegroundColor Cyan
& kubectl apply -f https://github.com/cert-manager/cert-manager/releases/latest/download/cert-manager.yaml
Check-LastExit 'Failed to install cert-manager'
Write-Host "Waiting for cert-manager pods to be Ready... (this can take a while)" -ForegroundColor Cyan
& kubectl -n cert-manager wait --for=condition=Ready pod -l app=cert-manager --timeout=180s

# 6) Apply manifests
Write-Host "Applying manifests/..." -ForegroundColor Cyan
$manifests = Get-ChildItem -Path .\manifests -Filter *.yaml -Recurse | Sort-Object Name
foreach ($m in $manifests) {
    Write-Host "kubectl apply -f $($m.FullName)" -ForegroundColor Gray
    & kubectl apply -f $m.FullName
    if ($LASTEXITCODE -ne 0) { Write-Warning "Failed to apply $($m.Name)" }
}

# 7) Wait for deployments
Write-Host "Waiting for deployments in namespace 'workshop'..." -ForegroundColor Cyan
& kubectl -n workshop wait --for=condition=Available deployment/front --timeout=120s
& kubectl -n workshop wait --for=condition=Available deployment/api --timeout=120s

# 8) Add hosts entry for workshop.local
$hostEntry = '127.0.0.1 workshop.local'
$hostsPath = "$env:WINDIR\System32\drivers\etc\hosts"
$hostsContent = Get-Content $hostsPath -ErrorAction SilentlyContinue
if ($hostsContent -notcontains $hostEntry) {
    Write-Host "Adding hosts entry: $hostEntry" -ForegroundColor Cyan
    Add-Content -Path $hostsPath -Value "`n# added by tp-s4 apply-all.ps1`n$hostEntry`n"
} else {
    Write-Host "Hosts entry already present." -ForegroundColor Green
}

# 9) Give cert-manager some time to issue the certificate
Write-Host "Waiting briefly for cert-manager to issue TLS certificate..." -ForegroundColor Cyan
Start-Sleep -Seconds 10

# 10) Output test commands
Write-Host "Deploy complete. Test endpoints:" -ForegroundColor Green
Write-Host "Front (browser): https://workshop.local/front" -ForegroundColor White
Write-Host "API   (browser): https://workshop.local/api/status/200" -ForegroundColor White
Write-Host "curl (skip cert check): curl.exe -k https://workshop.local/front" -ForegroundColor Yellow
Write-Host "To demonstrate rollback (example):" -ForegroundColor White
Write-Host "kubectl -n workshop set image deployment/front front=nginx:broken" -ForegroundColor Yellow
Write-Host "kubectl -n workshop rollout status deploy/front" -ForegroundColor Yellow
Write-Host "kubectl -n workshop rollout undo deploy/front" -ForegroundColor Yellow

Write-Host "All done." -ForegroundColor Cyan
