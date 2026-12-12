#!/usr/bin/env bash
#
# CSC 124 — instructor class sync. Run on YOUR computer, signed in to gh as
# the instructor, with permission to manage the org:
#
#   gh auth refresh -s admin:org        # one time
#   bash instructor/sync-class.sh                  # uses today's session from sessions.json
#   bash instructor/sync-class.sh CSC124-OL1A-SP27 # or name the org
#   bash instructor/sync-class.sh CSC124-OL1A-SP27 roster.txt   # also invite these usernames
#
# What it does:
#   1. Accepts repo-access invitations from students who submitted before
#      joining the class org (submit gives you access to their personal repo).
#   2. Invites each of those students to the class org BY USERNAME, so no
#      school email is needed. Their next `submit` accepts it (or shows them
#      the Join link) and moves their repo into the org.
#   3. Optionally invites every GitHub username listed in a roster file.
#   4. Re-sends invitations that expired (GitHub expires them after 7 days).
#   5. Lists who is still pending.
#
# Safe to run as often as you like (it skips anyone already invited or a member).
# Note: new orgs can send 50 invitations per 24 hours.

set -u

TOOLS_REPO="TGoetzUTF/csc124-tools"
ORG="${1:-}"
ROSTER="${2:-}"

if [ -z "$ORG" ]; then
  today=$(date '+%Y-%m-%d')
  ORG=$(gh api "repos/$TOOLS_REPO/contents/sessions.json" \
          -H "Accept: application/vnd.github.raw+json" \
          --jq "[.sessions[] | select(.start <= \"$today\" and \"$today\" <= .end) | .org] | first // empty" 2>/dev/null) \
    || ORG=""
fi
[ -n "$ORG" ] || { echo "No org given and no session in sessions.json covers today."; exit 1; }
echo "Class org: $ORG"

# Invite one GitHub user to the org unless they're already a member or invited.
invite_user() {
  local user="$1" state
  state=$(gh api "orgs/$ORG/memberships/$user" --jq .state 2>/dev/null) || state="none"
  [ -n "$state" ] || state="none"
  case "$state" in
    active)  echo "  = $user is already a member" ;;
    pending) echo "  = $user already has a pending invitation" ;;
    *)
      if gh api --method PUT "orgs/$ORG/memberships/$user" -f role=member >/dev/null 2>&1; then
        echo "  + invited $user"
      else
        echo "  ! could not invite $user (check the username, or the 50-per-day limit)"
      fi
      ;;
  esac
}

echo
echo "1-2. Repo-access invitations from students not yet in the org:"
gh api user/repository_invitations --paginate \
   --jq '.[] | [.id, .inviter.login, .repository.full_name] | @tsv' 2>/dev/null |
while IFS=$'\t' read -r id who repo; do
  case "$repo" in */csc124-*) ;; *) continue ;; esac
  gh api --method PATCH "user/repository_invitations/$id" >/dev/null 2>&1 \
    && echo "  accepted access to $repo"
  invite_user "$who"
done

if [ -n "$ROSTER" ]; then
  echo
  echo "3. Roster ($ROSTER):"
  while read -r user _; do
    user="${user%%#*}"; user="${user//[[:space:]]/}"
    [ -n "$user" ] && invite_user "$user"
  done < "$ROSTER"
fi

echo
echo "4. Expired invitations:"
gh api "orgs/$ORG/failed_invitations" --paginate \
   --jq '.[] | [(.login // ""), (.email // ""), .failed_reason] | @tsv' 2>/dev/null |
while IFS=$'\t' read -r login email reason; do
  if [ -n "$login" ]; then
    echo "  ($reason)"; invite_user "$login"
  elif [ -n "$email" ]; then
    gh api --method POST "orgs/$ORG/invitations" -f email="$email" -f role=direct_member >/dev/null 2>&1 \
      && echo "  + re-sent to $email ($reason)" \
      || echo "  ! could not re-send to $email"
  fi
done

echo
echo "5. Still pending (they can accept at https://github.com/orgs/$ORG/invitation):"
gh api "orgs/$ORG/invitations" --paginate \
   --jq '.[] | "  \(.login // .email)  (invited \(.created_at[:10]))"' 2>/dev/null
