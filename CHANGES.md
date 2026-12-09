# Changes to FileAnomalyDetector.R

Date: 2026-12-09

This document lists the bug fixes in `FileAnomalyDetector.R`. These changes do not add new functions and do not change the database tables.

## Summary

| # | Function | Line | Problem | Result of the fix |
|---|---|---|---|---|
| 1 | `.where` | 27 | The dates in the SQL `between` filter were in the wrong order. | The query now finds the rows of the last 30 days. |
| 2 | `.where` | 29 | The `sprintf` format was not valid and did not use `w`. | The column filter now works. |
| 3 | `insert_record` | 60 | The function used the global `pconn`. | The function now uses the object's connection. |
| 4 | `insert_record` | 74 | The function used the global `pconn`. | The function now uses the object's connection. |
| 5 | `calculate_stats` | 88 | `return()` received two arguments. | An all-NA numeric column no longer stops the script. |
| 6 | `calculate_stats` | 89 | The lookup in the previous file was outside `tryCatch`. | A column that is not in the previous file no longer stops the script. |

## Details

### 1. Date order in `.where` (line 27)

**Before:**
```r
self$type, self$region, dated-1,dated-31)
```

**After:**
```r
self$type, self$region, dated-31, dated-1)
```

**Why:** In PostgreSQL, `x between a and b` is true only when `a <= x <= b`. The old code put the later date first, so the query always returned no rows.

### 2. Format string in `.where` (line 29)

**Before:**
```r
return(sprintf("% and column_name = '%s'",column_name))
```

**After:**
```r
return(sprintf("%s and column_name = '%s'", w, column_name))
```

**Why:** `"% a"` is not a valid `sprintf` format, so R stopped with an error. Also, the old code did not include the filter `w`, so the type, region and date conditions were missing.

### 3 and 4. Database connection in `insert_record` (lines 60 and 74)

**Before:**
```r
dbWriteTable(pconn, 'file_stat', ...)
dbWriteTable(pconn, 'file_column_stat', ...)
```

**After:**
```r
dbWriteTable(self$pconn, 'file_stat', ...)
dbWriteTable(self$pconn, 'file_column_stat', ...)
```

**Why:** The old code used a global variable named `pconn`. It worked only when that variable existed outside the object. Now the method uses the connection that you give to `FileAnomalyDetector$new()`.

### 5. Return value for an all-NA column in `calculate_stats` (line 88)

**Before:**
```r
if (cnt == 0) return(cnt,rep(as.numeric(NA),8))
```

**After:**
```r
if (cnt == 0) return(c(cnt,rep(as.numeric(NA),8)))
```

**Why:** `return()` accepts only one argument. For a numeric column with only NA values, R stopped with an error. Now the function returns a vector of 9 values: the count (0) and 8 NA values.

### 6. Previous-file lookup in `calculate_stats` (line 89)

**Before:**
```r
v2 <- df.prev[ids,col]
.corr <- tryCatch(cor(v,v2,use='complete.obs'), error = function(e) return(as.numeric(NA)))
```

**After:**
```r
.corr <- tryCatch(cor(v,df.prev[ids,col],use='complete.obs'), error = function(e) return(as.numeric(NA)))
```

**Why:** When a column was in the current file but not in the previous file, `df.prev[ids, col]` stopped the script with the error "undefined columns selected". Now this lookup is inside `tryCatch`, so the correlation is NA and the script continues.

## Testing

These changes are not tested. R is not installed on the computer where the changes were made. Before you use the script in production, do these steps:

1. Load the file in R: `source("FileAnomalyDetector.R")`.
2. Run `insert_record` for one pair of files.
3. Make sure that new rows are in the `file_stat` and `file_column_stat` tables.
4. Run `fad$.get('file_column_stat', 'mean_value', <date>, '<column name>')` and make sure that it returns two values that are not NA.
