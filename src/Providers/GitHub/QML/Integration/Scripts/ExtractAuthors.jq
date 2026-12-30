# ExtractAuthors.jq - reads one GitHub API response and prints the people, workflow runs and release it contains.
#
# Input: one JSON document, such as a pull request, issue, notification subject or workflow run.
# Output: one JSON object with authors, subjectWebUrl, subjectReference, actionRuns and release.

# The GitHub App slug from a https://github.com/apps/<slug> profile URL, without query or fragment.
# Returns an empty string for any other URL.
def appSlug($profileUrl):
  if (($profileUrl // "") | startswith("https://github.com/apps/")) then
    ($profileUrl | split("?")[0] | split("#")[0] | split("/"))[-1]
  else
    ""
  end;

# The input when it is an object, otherwise an empty object.
def asObject:
  if type == "object" then
    .
  else
    {}
  end;

# Arrays are walked from the last element to the first, so the newest entries come first.
def newestFirst:
  if type == "array" then
    reverse[]
  else
    .
  end;

# Turns one actor-like object into login, avatarUrl, htmlUrl and type.
# Apps have no login, so their slug and profile URL stand in for it.
def authorFromObject:
  . as $actor
  | (($actor.html_url? // $actor.htmlUrl? // "") as $htmlUrl
    | ($actor.login? // $actor.slug? // appSlug($htmlUrl) // "") as $login
    | ($actor.avatar_url? // $actor.avatarUrl? // $actor.logo_url? // $actor.logoUrl?
        // (if appSlug($htmlUrl) != "" then $htmlUrl + ".png?size=128" else "" end)) as $avatarUrl
    | {
        login: $login,
        avatarUrl: $avatarUrl,
        htmlUrl: ($htmlUrl // (if ($actor.slug? // "") != "" then "https://github.com/apps/" + $actor.slug else "" end)),
        type: ($actor.type? // (if appSlug($htmlUrl) != "" then "App" else "" end))
      });

# An author is kept only when it has a login and at least one link to show.
def validAuthor:
  authorFromObject
  | select(
      (.login // "") != ""
      and (((.avatarUrl // "") != "") or ((.htmlUrl // "") != ""))
    );

# The fields of one GitHub object that can name a person or an app.
def authorSourceFields($object):
  $object.actor?,
  $object.triggering_actor?,
  $object.user?,
  $object.author?,
  $object.sender?,
  $object.creator?,
  $object.merged_by?,
  $object.closed_by?,
  $object.dismissed_by?;

# One entry per distinct login, profile URL and avatar, keeping the first one seen.
def uniqueAuthors:
  reduce .[] as $author ([];
    if any(.[]; .login == $author.login and .htmlUrl == $author.htmlUrl and .avatarUrl == $author.avatarUrl) then
      .
    else
      . + [$author]
    end);

# Workflow runs as the plugin shows them, with their actor and triggering actor.
def workflowRunSummaries:
  map({
    htmlUrl: (.html_url // ""),
    runNumber: ((.run_number // "") | tostring),
    name: (.name // ""),
    displayTitle: (.display_title // ""),
    headBranch: (.head_branch // ""),
    conclusion: (.conclusion // ""),
    updatedAt: (.updated_at // ""),
    actor: (if .actor? then (.actor | authorFromObject) else null end),
    triggeringActor: (if .triggering_actor? then (.triggering_actor | authorFromObject) else null end)
  });

# The release, when the response names a tag and has a web address; null otherwise.
def releaseSummary($root):
  if (($root.tag_name // "") != "" and ($root.html_url // "") != "") then
    {
      tagName: ($root.tag_name // ""),
      htmlUrl: ($root.html_url // "")
    }
  else
    null
  end;

asObject as $root
| {
    authors: ([newestFirst as $node | authorSourceFields($node) | validAuthor] | uniqueAuthors),
    subjectWebUrl: ($root.html_url // ""),
    subjectReference: (($root.subjectReference // $root.subject_reference // $root.run_number // "") | tostring),
    actionRuns: (($root.workflow_runs // []) | workflowRunSummaries),
    release: releaseSummary($root)
  }
