#!/usr/bin/env bash

# Purpose: Clone all repositories from an Azure DevOps project. This script can be used to easily clone all repositories and wikis, even 
# at a later stage.

set -e

# Some defaults.
ORGANIZATION=
PROJECT=
PAT=

while getopts "o:p:a:h" opt ; do
  case $opt in
    o)
      ORGANIZATION=${OPTARG}
      ;;
    p)
      PROJECT=${OPTARG}
      ;;
    a)
      PAT=${OPTARG}
      ;;
    :)
      echo "Error: Option -$OPTARG requires an argument."
      exit 1
      ;;
    *)
      echo "Usage: $0 -o <organization> -p <project> -a <PAT token> [-h]"
      echo "-o          : The Azure DevOps organization name"
      echo "-p          : The project name"
      echo "-a          : The PAT token to use"
      echo "-h          : Please send help"
      exit 0
      ;;
  esac
done

# Check if all required variables are set
if [ -z "$ORGANIZATION" ] || [ -z "$PROJECT" ] || [ -z "$PAT" ]; then
  echo "Error: All parameters -o, -p, and -a are required."
  exit 1
fi

repogitbaseurl="https://dev.azure.com/${ORGANIZATION}/${PROJECT// /%20}/_git/"
repoapiurl="https://dev.azure.com/${ORGANIZATION}/${PROJECT// /%20}/_apis/git/repositories?api-version=3.0"
authInfo=":$PAT"
base64AuthInfo="$(echo $authInfo | base64))"

# Check if the pat token is valid
status_code=$(curl --http1.1 --silent --output /dev/null --write-out "%{http_code}" \
  --url "$repoapiurl" -u ":$PAT" --header "Accept: application/json")

if [ "$status_code" -ne 200 ]; then
  echo "PAT token is invalid or does not have sufficient permissions."
  exit 1
fi

# Get the repos for your project
curl -v --http1.1 --url "$repoapiurl" -u "$user:$PAT" \
  --header "Accept: application/json" \
  --output "/tmp/${PROJECT}-repos.json"

# Get the wikis for your project
wikiapiurl="https://dev.azure.com/${ORGANIZATION}/${PROJECT// /%20}/_apis/wiki/wikis?api-version=7.1"
curl -v --http1.1 --url "$wikiapiurl" -u "$user:$PAT" \
  --header "Accept: application/json" \
  --output "/tmp/${PROJECT}-wikis.json"
 
# Now loop through the repos.json file
echo "Cloning all repositories for project: $PROJECT ..."
sshUrl=`cat "/tmp/${PROJECT}-repos.json" | jq  "[.value[] | .sshUrl]"`
for row in $(echo "$sshUrl" | jq -r '.[]'); do
    
    repo=`printf '%s\n' "${row##*/}"`
    
    # Query the azure devops api to check if the repository is disabled
    repoapiurl="https://dev.azure.com/$ORGANIZATION/${PROJECT// /%20}/_apis/git/repositories/$repo?api-version=7.1-preview.1"
    # Check if the repository is disabled
    status_code=$(curl --http1.1 --output /dev/null --silent --write-out "%{http_code}" \
      --url "$repoapiurl" -u ":$PAT" --header "Accept: application/json")
    if [ "$status_code" -ne 200 ]; then
        echo "Repository $repo is disabled or does not exist, skipping it."
        continue
    fi

    echo $repo 

    if [ ! -d "$repo" ]; then
        git clone $sshUrl > /dev/null || true
    fi

    #switch directory to repo
    pushd $repo > /dev/null

    git fetch --prune

    popd > /dev/null
done

# Now loop through the wikis.json file
echo "Cloning all wikis for project: $PROJECT ..."
# Filter on type = projectWiki
name=`cat "/tmp/${PROJECT}-wikis.json" | jq  "[.value[] | select(.type == \"projectWiki\") | .name]"`
for row in $(echo "$name" | jq -r '.[]'); do
  wiki=`printf '%s\n' "${row##*/}"`
    
  echo $wiki

  if [ ! -d "$wiki" ]; then
      git clone git@ssh.dev.azure.com:v3/${ORGANIZATION}/${PROJECT// /%20}/$wiki
  fi
  
  #switch directory to repo
  pushd $wiki > /dev/null

  git fetch --prune

  popd > /dev/null
done
