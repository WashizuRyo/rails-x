module DevelopmentSeedUsers
  def self.create
    (1..5).map do |number|
      User.find_or_create_by!(email: "#{number}@example.test") do |user|
        user.password = "rails-x-dev-password"
        user.skip_confirmation!
      end
    end
  end
end
