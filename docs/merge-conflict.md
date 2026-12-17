# Merge Conflict Exercise

A deliberate README conflict was created after the initial deployment commit. A documentation feature branch changed the project introduction, while a temporary parallel branch changed that same line independently. Merging the parallel branch into the feature branch produced Git's `<<<<<<<`, `=======`, and `>>>>>>>` markers. The feature version was resolved to preserve the deployment purpose and the documentation links; all markers were removed and the result was committed.

## Workflow

```bash
git switch -c docs/readme-update
git switch -c docs/readme-parallel main
git switch docs/readme-update
# Commit a README edit on docs/readme-update
# Commit a different edit to that same line on docs/readme-parallel
git merge docs/readme-parallel
# Resolve README.md, remove markers, then:
git add README.md
git commit -m "Resolve README merge conflict"
git log --oneline --graph --decorate -n 10
```

The actual branch, merge, resolution, and graph output are recorded in `command-outputs.log`. The conflict demonstration branch was temporary; the resolved feature branch was integrated through the GitHub pull request. No conflict markers remain in the final tracked files.
