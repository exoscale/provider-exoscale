# Release Notes

## UNRELEASED

### IMPROVEMENTS:
- automatic: bump terraform provider version 0.79.1

### BUG FIXES:

### BREAKING CHANGES:

### FEATURES:

## v0.2.0 - terraform release: v0.78.1

### IMPROVEMENTS:
- automatic: bump terraform provider version 0.78.1
- automatic: bump terraform provider version 0.73.0

### BUG FIXES:

### BREAKING CHANGES:

### FEATURES:
- Publish per-resource DBaaS `endpoint`, `host`, `port`, `uri`, `jdbc-uri`, `dbname`, `username`, `password`, and `clusterCA` aliases in connection secrets when available.

## v0.1.1 - terraform release: 0.71.0

### IMPROVEMENTS:
- feat: bump terraform provider version 0.71.0 #49
- automatic: bump terraform provider version 0.69.2
- automatic: bump terraform provider version 0.69.1

### BUG FIXES:
- fix: make pull-doc to get the latest version during provider version bump #49
- allow terraform provider init with upgrade #29

### BREAKING CHANGES:

### FEATURES:

## v0.1.0 - terraform release: v0.68.0

### FEATURES:
- init exoscale provider


## Template For Future Releases

```
## vX.Y.Z - terraform release: vA.B.C
### IMPROVEMENTS:
- ...
### BUG FIXES:
- ...
### BREAKING CHANGES:
- ...
### FEATURES:
- ...
```
