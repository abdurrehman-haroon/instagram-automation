module Consumer
  # One FAQ or policy. Entries are stored as a list on the business content, so an entry's id is its place in it.
  class KnowledgeEntriesController < ApplicationController
    FIELDS = { "faqs" => :faq_entries, "policies" => :policy_entries }.freeze

    before_action :set_entries
    before_action :set_entry, only: %i[edit update destroy]

    def new
      @entry = { "title" => "", "keywords" => [], "answer" => "" }
    end

    def create
      @entry = entry_params
      return render(:new, status: :unprocessable_entity) unless valid?(@entry)

      save!(@entries + [ @entry ], "Added.")
    end

    def edit
    end

    def update
      @entry = entry_params
      return render(:edit, status: :unprocessable_entity) unless valid?(@entry)

      entries = @entries.dup
      entries[@index] = @entry
      save!(entries, "Saved.")
    end

    def destroy
      entries = @entries.dup
      entries.delete_at(@index)
      save!(entries, "Deleted.")
    end

    private

    def set_entries
      account = InstagramAccount.singleton
      account.save! unless account.persisted?
      @content = account.business_content || account.build_business_content(profile: {}, faq_entries: [], policy_entries: [])
      @kind = params[:kind]
      @entries = @content.public_send(FIELDS.fetch(@kind)).map(&:stringify_keys)
    end

    def set_entry
      @index = Integer(params[:id], exception: false)
      raise ActiveRecord::RecordNotFound unless @index && @entries[@index]

      @entry = @entries[@index]
    end

    def entry_params
      form = params.require(:entry).permit(:title, :keywords, :answer)
      { "title" => form[:title].to_s.strip, "keywords" => form[:keywords].to_s.split(",").map(&:strip).compact_blank,
        "answer" => form[:answer].to_s.strip }
    end

    def valid?(entry)
      @error = "Title and answer are needed." if entry["title"].blank? || entry["answer"].blank?
      @error.nil?
    end

    def save!(entries, notice)
      @content.update!(FIELDS.fetch(@kind) => entries)
      redirect_to knowledge_path, notice: notice
    end
  end
end
