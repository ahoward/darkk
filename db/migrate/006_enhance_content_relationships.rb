class EnhanceContentRelationships
  def self.up(db)
    db.execute "ALTER TABLE content_relationships ADD COLUMN crawl_session_id INTEGER"
    db.execute "ALTER TABLE content_relationships ADD COLUMN discovery_depth INTEGER"
    db.execute "ALTER TABLE content_relationships ADD COLUMN link_text TEXT"
    db.execute "ALTER TABLE content_relationships ADD COLUMN link_position INTEGER"
    db.execute "ALTER TABLE content_relationships ADD COLUMN link_context TEXT"

    db.execute "CREATE INDEX idx_content_relationships_crawl ON content_relationships(crawl_session_id)"
    db.execute "CREATE INDEX idx_content_relationships_depth ON content_relationships(discovery_depth)"
  end

  def self.down(db)
    db.execute "DROP INDEX idx_content_relationships_depth"
    db.execute "DROP INDEX idx_content_relationships_crawl"
    db.execute "ALTER TABLE content_relationships DROP COLUMN link_context"
    db.execute "ALTER TABLE content_relationships DROP COLUMN link_position"
    db.execute "ALTER TABLE content_relationships DROP COLUMN link_text"
    db.execute "ALTER TABLE content_relationships DROP COLUMN discovery_depth"
    db.execute "ALTER TABLE content_relationships DROP COLUMN crawl_session_id"
  end
end