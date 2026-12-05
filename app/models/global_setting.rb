class GlobalSetting < ApplicationRecord
  validates :name, uniqueness: true

  BASE_KEYS = %w[
    meal_analysis_model
    vapid_public_key
    vapid_private_key
    vapid_contact_email
  ]

  def self.setting_keys
    (BASE_KEYS + LlmConfig.api_key_providers.map { |provider| "#{provider}_api_key" }).uniq
  end

  def self.get(key)
    setting = find_or_create_by(name: key)
    setting.value
  end

  def self.set(key, value)
    setting = find_or_initialize_by(name: key)
    setting.value = value
    setting.save!
  end
end
