#!/usr/bin/env bash

# Purpose: Pull all changes from all repositories. This script is usefull in order to get all latest changes in main or master in your local repositories.

set -e

ORGANIZATION=`cat cloneallrepos.sh | grep ^ORGANIZATION= | cut -d= -f2 | xargs`
PROJECT=`cat cloneallrepos.sh  | grep ^PROJECT= | cut -d= -f2 | xargs`
PAT=`cat cloneallrepos.sh | grep ^PAT= | cut -d= -f2 | xargs`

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

# Revert to the main branch, get all data and remove all remote branches
for d in */; do
    # Check if the repository is disabled in the azure devops api
    # Query the azure devops api to check if the repository is disabled
    repoapiurl="https://dev.azure.com/$ORGANIZATION/${PROJECT// /%20}/_apis/git/repositories/$d?api-version=7.1-preview.1"
    # Check if the repository is disabled
    status_code=$(curl --http1.1 --output /dev/null --silent --write-out "%{http_code}" \
      --url "$repoapiurl" -u ":$PAT" --header "Accept: application/json")
    if [ "$status_code" -ne 200 ]; then
        echo "Repository $d is disabled or does not exist, skipping it."
        continue
    fi

    echo $d
    
    # If the directory doesn't end with .wiki, then continue
    git -C $d config pull.rebase false
    if [[ "$d" != *.wiki/ ]]; then
        git -C $d checkout main || git -C $d checkout master
    fi
    git -C $d fetch --prune
    git -C $d pull
done
