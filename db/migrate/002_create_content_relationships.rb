# Migration: Create Content Relationships Table
#
# Creates the content_relationships table to track relationships between
# parent content and embedded resources (images, stylesheets, scripts, etc.)
#
# Fields:
# - parent_content_id: Foreign key to scraped_contents (parent)
# - child_content_id: Foreign key to scraped_contents (embedded resource)
# - relationship_type: Type of relationship (image, stylesheet, script, video, etc.)
# - reference_context: HTML tag or CSS context where referenced
# - created_at: Timestamp when relationship was discovered
#
# Includes foreign key constraints and performance indexes

class CreateContentRelationships
  def self.up(db)
    # Create content_relationships table
    db.execute <<~SQL
      CREATE TABLE content_relationships (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        parent_content_id INTEGER NOT NULL,
        child_content_id INTEGER NOT NULL,
        relationship_type VARCHAR(50) NOT NULL,
        reference_context TEXT,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        FOREIGN KEY (parent_content_id) REFERENCES scraped_contents(id) ON DELETE CASCADE,
        FOREIGN KEY (child_content_id) REFERENCES scraped_contents(id) ON DELETE CASCADE,
        UNIQUE(parent_content_id, child_content_id, relationship_type)
      )
    SQL

    # Add indexes for performance
    db.execute("CREATE INDEX idx_content_relationships_parent ON content_relationships(parent_content_id)")
    db.execute("CREATE INDEX idx_content_relationships_child ON content_relationships(child_content_id)")
    db.execute("CREATE INDEX idx_content_relationships_type ON content_relationships(relationship_type)")

    # Add composite index for common queries
    db.execute("CREATE INDEX idx_content_relationships_parent_type ON content_relationships(parent_content_id, relationship_type)")

    puts "Created content_relationships table with indexes"
  end

  def self.down(db)
    # Drop indexes first
    db.execute("DROP INDEX IF EXISTS idx_content_relationships_parent")
    db.execute("DROP INDEX IF EXISTS idx_content_relationships_child")
    db.execute("DROP INDEX IF EXISTS idx_content_relationships_type")
    db.execute("DROP INDEX IF EXISTS idx_content_relationships_parent_type")

    # Drop table
    db.execute("DROP TABLE IF EXISTS content_relationships")

    puts "Dropped content_relationships table and indexes"
  end
end