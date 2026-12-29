module ApplicationHelper
  def icon_label(icon, text)
    tag.i(class: "bi bi-#{icon} me-1", aria: { hidden: true }) + text
  end
end
