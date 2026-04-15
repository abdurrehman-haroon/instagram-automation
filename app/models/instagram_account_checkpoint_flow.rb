class InstagramAccountCheckpointFlow < ApplicationRecord
  include NormalizesJsonAttributes

  SUPPORTED_CHECKPOINT_SLUGS = %w[
    capture_product_context
    discuss_pricing
    discuss_delivery
    discuss_charges
    confirm_purchase_intent
    collect_phone
    collect_city
    handoff
  ].freeze

  DEFAULT_NAME = "Default Buyer Flow".freeze
  DEFAULT_SLUG = "default_buyer_flow".freeze

  belongs_to :instagram_account

  scope :active, -> { where(is_active: true) }

  validates :name, :slug, presence: true
  validate :definition_has_checkpoints

  before_validation :apply_defaults

  def definition
    self.class.instagram_account_checkpoint_flow_definition_normalizer(self[:definition],
      supported_slugs: SUPPORTED_CHECKPOINT_SLUGS
    )
  end

  def definition=(value)
    super(self.class.instagram_account_checkpoint_flow_definition_normalizer(value,
      supported_slugs: SUPPORTED_CHECKPOINT_SLUGS
    ))
  end

  private

  def apply_defaults
    self.name = DEFAULT_NAME if name.blank?
    self.slug = DEFAULT_SLUG if slug.blank?
  end

  def definition_has_checkpoints
    return if definition.fetch("checkpoints").any?

    errors.add(:definition, "must include at least one checkpoint")
  end
end
