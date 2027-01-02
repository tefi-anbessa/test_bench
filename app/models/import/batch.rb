# app/models/import/batch.rb
module Import
  # Staging record for one spreadsheet-import wizard run (upload -> map
  # columns -> dry-run review -> commit). It exists only to carry the
  # uploaded file and the user's confirmed column mapping between requests,
  # not as a record of what was imported: it's destroyed when the import is
  # committed or cancelled (see Import::BatchesController), and one left
  # unfinished is purged once it expires (see .purge_expired!).
  class Batch < ApplicationRecord
    self.table_name = "import_batches"

    enum :status, { uploaded: 0, mapped: 1, validated: 2 }

    belongs_to :user
    belongs_to :project
    belongs_to :discipline, optional: true

    validates :importer_key, presence: true
    validates :original_filename, presence: true
    validates :file_data, presence: true
    validates :expires_at, presence: true

    scope :expired, -> { where(expires_at: ...Time.current) }

    # Deletes every user's expired batches - run whenever a new batch is
    # created (see Importable#create_import), in place of a scheduled job.
    def self.purge_expired!
      expired.delete_all
    end

    before_validation :set_default_expiry, on: :create

    def importer_class
      Import::Base.registered(importer_key)
    end

    def importer
      importer_class.new(self)
    end

    private

    def set_default_expiry
      self.expires_at ||= 1.day.from_now
    end
  end
end
