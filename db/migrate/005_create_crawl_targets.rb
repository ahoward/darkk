class CreateCrawlTargets
  def self.up(db)
    db.execute <<~SQL
      CREATE TABLE crawl_targets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        crawl_session_id INTEGER NOT NULL,
        url TEXT NOT NULL,
        url_hash VARCHAR(32) NOT NULL,
        parent_url TEXT,
        depth_level INTEGER NOT NULL DEFAULT 0,
        discovery_time TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        processing_started_at TIMESTAMP,
        processing_completed_at TIMESTAMP,
        status VARCHAR(20) NOT NULL DEFAULT 'pending',
        error_message TEXT,
        retry_count INTEGER NOT NULL DEFAULT 0,
        priority_score REAL DEFAULT 1.0,
        content_type VARCHAR(100),
        content_size INTEGER,
        scraped_content_id INTEGER,
        FOREIGN KEY (crawl_session_id) REFERENCES crawl_sessions(id),
        FOREIGN KEY (scraped_content_id) REFERENCES scraped_content(id)
      )
    SQL

    db.execute "CREATE INDEX idx_crawl_targets_session_status ON crawl_targets(crawl_session_id, status)"
    db.execute "CREATE INDEX idx_crawl_targets_priority ON crawl_targets(priority_score DESC)"
    db.execute "CREATE INDEX idx_crawl_targets_depth ON crawl_targets(depth_level)"
    db.execute "CREATE INDEX idx_crawl_targets_hash ON crawl_targets(url_hash)"
    db.execute "CREATE UNIQUE INDEX idx_crawl_targets_session_hash ON crawl_targets(crawl_session_id, url_hash)"
  end

  def self.down(db)
    db.execute "DROP TABLE crawl_targets"
  end
end