# Merge Conflict Exercise

A real same-line conflict was created after the initial deployment commit. Branch `docs/readme-resolution` changed the README heading to `STDE202 Production Web Deployment`; independent branch `docs/readme-parallel` changed that same line to `STDE202 Secure App Delivery`. Merging the parallel branch into the resolution branch stopped with a content conflict.

The conflicting hunk was:

| Marker | Meaning in this conflict |
|---|---|
| `<<<<<<< HEAD` | Start of the current branch version |
| `# STDE202 Production Web Deployment` | Current branch content |
| `=======` | Separates the competing versions |
| `# STDE202 Secure App Delivery` | Incoming branch content |
| `>>>>>>> docs/readme-parallel` | End of the incoming branch version |

The resolution retained the canonical `# STDE202 DevOps Web Application` heading and existing documentation text, then committed the resolved merge. The merge graph captured from Git was:

```text
*   ff9b3a9 Resolve README merge conflict
|\
| * 3e2b9cc Update README project heading
* | 3f9963d Refine README deployment heading
|/
* cd9c50f Build secure Flask deployment project
```

`docs/readme-resolution` is the feature branch intended for pull-request integration. `docs/readme-parallel` was a local-only exercise branch. The raw merge output, conflict markers, and graph are preserved in `command-outputs.log`. The final `README.md` has no unresolved markers.
