#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Clone all repositories and wikis from an Azure DevOps project.

.DESCRIPTION
    Queries the Azure DevOps REST API for all repos and wikis in the project,
    then clones them (if missing) or fetches the latest changes (if already cloned).

.PARAMETER Organization
    The Azure DevOps organization name

.PARAMETER Project
    The Azure DevOps project name

.PARAMETER Pat
    Personal Access Token
#>

param (
    [Parameter(Mandatory = $true)]
    [string]$Organization,

    [Parameter(Mandatory = $true)]
    [string]$Project,

    [Parameter(Mandatory = $true)]
    [string]$Pat
)

# Encode PAT for Authorization header
$authHeader = "Basic " + [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes(":$Pat"))
$headers = @{
    Authorization = $authHeader
    Accept        = "application/json"
}

# Base URLs
$repoApiUrl = "https://dev.azure.com/$Organization/$([System.Web.HttpUtility]::UrlEncode($Project))/_apis/git/repositories?api-version=7.1-preview.1"
$wikiApiUrl = "https://dev.azure.com/$Organization/$([System.Web.HttpUtility]::UrlEncode($Project))/_apis/wiki/wikis?api-version=7.1-preview.1"

# Validate PAT
try {
    Invoke-RestMethod -Uri $repoApiUrl -Headers $headers -Method Get -ErrorAction Stop | Out-Null
}
catch {
    Write-Host "PAT token is invalid or does not have sufficient permissions." -ForegroundColor Red
    exit 1
}

# --- Clone repositories ---
Write-Host "Cloning all repositories for project: $Project ..." -ForegroundColor Cyan
$repos = (Invoke-RestMethod -Uri $repoApiUrl -Headers $headers -Method Get).value

foreach ($repo in $repos) {
    $repoName = $repo.name
    $remoteUrl = $repo.remoteUrl   # HTTPS remote URL

    # Check repo status (enabled?)
    $repoCheckUrl = "https://dev.azure.com/$Organization/$([System.Web.HttpUtility]::UrlEncode($Project))/_apis/git/repositories/$repoName?api-version=7.1-preview.1"
    try {
        Invoke-RestMethod -Uri $repoCheckUrl -Headers $headers -Method Get -ErrorAction Stop | Out-Null
    }
    catch {
        Write-Host "Repository $repoName is disabled or does not exist, skipping it." -ForegroundColor Yellow
        continue
    }

    Write-Host "Processing repository: $repoName"

    if (-not (Test-Path $repoName)) {
        git clone $remoteUrl | Out-Null
    }

    git -C $repoName fetch --prune
}

# --- Clone project wikis ---
Write-Host "Cloning all wikis for project: $Project ..." -ForegroundColor Cyan
$wikis = (Invoke-RestMethod -Uri $wikiApiUrl -Headers $headers -Method Get).value

foreach ($wiki in $wikis | Where-Object { $_.type -eq "projectWiki" }) {
    $wikiName = $wiki.name
    $remoteUrl = $wiki.repository.remoteUrl  # HTTPS repo URL for the wiki

    Write-Host "Processing wiki: $wikiName"

    if (-not (Test-Path $wikiName)) {
        git clone $remoteUrl | Out-Null
    }

    git -C $wikiName fetch --prune
}

