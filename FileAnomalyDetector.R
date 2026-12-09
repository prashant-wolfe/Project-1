# Edit by Prashant2
library(jsonlite)
library(RPostgreSQL)
library(R6)

.STAT.COLS <- strsplit("num_records,correlation,min_value,pct_25,pct_50,pct_75,max_value,mean_value,stddev_value",",",fixed=T)[[1]]


FileAnomalyDetector <- R6Class(
  
  public = list(
    pconn = NULL,
    type = NULL,
    region = NULL,
    dated = NULL,
    iden = NULL,
    
    initialize = function(pconn, type, region, iden = 'SEDOL'){
      self$pconn <- pconn
      self$type <- type
      self$region <- region
      self$iden <- iden
    },
    
    .where = function(dated, column_name = NULL) {
      w <- sprintf("file_type = '%s' and region = '%s' and dated between '%s' and '%s'",
              self$type, self$region, dated-31, dated-1)
      if (is.null(column_name)) return(w)
      return(sprintf("%s and column_name = '%s'", w, column_name))
    },
    .get = function(tbl, col, dated, column_name = NULL) {
      .select <- sprintf("avg(%s)-3*stddev(%s),avg(%s)+3*stddev(%s)",col,col,col,col)
      dbGetQuery(self$pconn,sprintf("select %s from %s where %s", 
                                    .select,tbl,self$.where(dated, column_name)))
    },
    insert_record = function(dated, curr.file, prev.file) {
      
      iden <- self$iden
      .dedup <- function(x) {
        ix.dup <- which(duplicated(x[[iden]]))
        if (length(ix.dup) > 0) {
          x <- x[-ix.dup,,drop=F]
        }
        rownames(x) <- x[[iden]]
        return(x)
      }
      
      df.curr <- .dedup(read.csv(curr.file, stringsAsFactors = F))
      df.prev <- .dedup(read.csv(prev.file, stringsAsFactors = F))
      
      file.stats <- data.frame(
                 file_type   = self$type, 
                 region      = self$region,
                 dated       = dated, 
                 row_count   = nrow(df.curr),
                 file_size   = file.info(curr.file)$size,
                 records_added = length(setdiff(df.curr[[iden]],df.prev[[iden]])),
                 records_removed = length(setdiff(df.prev[[iden]],df.curr[[iden]])))
      
      dbWriteTable(self$pconn, 'file_stat', file.stats, append = TRUE, row.names = FALSE)
                 
      
      stats <- self$calculate_stats(df.curr,df.prev)
      
      colnames(stats) <- .STAT.COLS
      
      stats <- data.frame(
                file_type = self$type, 
                region = self$region, 
                column_name = rownames(stats), 
                dated = dated, 
                stats)
      
      dbWriteTable(self$pconn, 'file_column_stat', stats, append = TRUE, row.names = FALSE)
    },
    
    calculate_stats = function(df.curr,df.prev){
      COLS <- colnames(df.curr)
      ids <- rownames(df.curr)
      
      m <- sapply(COLS, function(col) {
        v <- df.curr[[col]]
        cnt <- sum(!is.na(v))
        
        if (!is.numeric(v)) {
          c(cnt,rep(as.numeric(NA),8))
        } else {
          if (cnt == 0) return(c(cnt,rep(as.numeric(NA),8)))
          .corr <- tryCatch(cor(v,df.prev[ids,col],use='complete.obs'), error = function(e) return(as.numeric(NA)))
          v <- sort(v[!is.na(v)])
          n <- length(v)
          c(cnt, .corr, v[1],v[ceiling(0.25 * n)], v[ceiling(0.50 * n)], v[ceiling(0.75 * n)], v[n], mean(v), sd(v))
        }
      })
      m <- t(m)
      rownames(m) <- COLS
      return(m)
    }
  )
)

if (F) {
  pconn <- get_postgress_conn('devops','postgres/devops')
  fad <- FileAnomalyDetector$new(pconn, 'TALIA', 'ANZ')
  fls <- list.files('/mnt/ebs1/data/Share/TALIA/daily_update/', pattern = 'ANZ', full.names = T)
  
  for (i in 636:length(fls)) {
    print(i)  
    curr.file <- fls[i]
    dated <- as.Date(substr(tail(strsplit(basename(curr.file),'_',fixed=T)[[1]],1),1,8),'%Y%m%d')
    fad$insert_record(dated = dated, curr.file = curr.file, prev.file = fls[i-1])
  }
}
