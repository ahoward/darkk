class CreateCrawlSessions
  def self.up(db)
    db.execute <<~SQL
      CREATE TABLE crawl_sessions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        started_at TIMESTAMP NOT NULL,
        completed_at TIMESTAMP,
        status VARCHAR(20) NOT NULL DEFAULT 'active',
        seed_urls JSON NOT NULL,
        max_depth INTEGER NOT NULL DEFAULT 3,
        max_breadth INTEGER NOT NULL DEFAULT 100,
        max_urls INTEGER NOT NULL DEFAULT 1000,
        max_duration INTEGER NOT NULL DEFAULT 3600,
        concurrent_workers INTEGER NOT NULL DEFAULT 5,
        respect_robots BOOLEAN NOT NULL DEFAULT 0,
        url_filters JSON,
        total_urls_crawled INTEGER NOT NULL DEFAULT 0,
        total_urls_discovered INTEGER NOT NULL DEFAULT 0,
        total_errors INTEGER NOT NULL DEFAULT 0,
        created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
      )
    SQL

    db.execute "CREATE INDEX idx_crawl_sessions_status ON crawl_sessions(status)"
    db.execute "CREATE INDEX idx_crawl_sessions_started_at ON crawl_sessions(started_at)"
    db.execute "CREATE INDEX idx_crawl_sessions_completed_at ON crawl_sessions(completed_at)"
  end

  def self.down(db)
    db.execute "DROP TABLE crawl_sessions"
  end
end