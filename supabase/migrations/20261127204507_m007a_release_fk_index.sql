-- M007a: cover the composite release-to-revision foreign key.
create index releases_revision_entry_fk_idx on cms.releases(revision_id,entry_id);
