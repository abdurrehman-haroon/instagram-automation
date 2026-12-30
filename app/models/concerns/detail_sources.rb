# Notes who added each detail, so the pages can say if the bot got it from the chat or the team typed it in.
# Set details_from to "team" before saving what someone entered on the dashboard. Everything else is the bot's.
# Only details that really change are noted: a form sends all its fields, also the untouched ones.
module DetailSources
  extend ActiveSupport::Concern

  included do
    class_attribute :sourced_details, default: []
    attr_accessor :details_from
    before_save :note_detail_sources
  end

  # "team", "bot", or nil when there is no detail or it was saved before this was noted.
  def detail_source(field)
    details_by[field.to_s]
  end

  private

  def note_detail_sources
    changed = sourced_details.select { |field| will_save_change_to_attribute?(field) }
    return if changed.empty?

    given = changed.select { |field| self[field].present? }
    sources = given.index_with(details_from || "bot")
    # A copy of an earlier record brings along who added its details.
    self.details_by = new_record? ? sources.merge(details_by) : details_by.except(*changed).merge(sources)
  end
end
