# When to Mock

Mock at **system boundaries** only:

- External APIs (payment, email, etc.)
- Databases (sometimes - prefer test DB)
- Time/randomness
- File system (sometimes)

Don't mock:

- Your own classes/modules
- Internal collaborators
- Anything you control

## Designing for Mockability

At system boundaries, design interfaces that are easy to mock:

**1. Use dependency injection**

Pass external dependencies in rather than creating them internally:

```ruby
# Easy to mock
class PaymentProcessor
  def initialize(client:)
    @client = client
  end

  def process(order)
    @client.charge(order.total)
  end
end

# Hard to mock
class PaymentProcessor
  def process(order)
    client = StripeClient.new(ENV.fetch("STRIPE_KEY"))
    client.charge(order.total)
  end
end
```

**2. Prefer SDK-style interfaces over generic fetchers**

Create specific methods for each external operation instead of one generic method with conditional logic:

```ruby
# GOOD: Each method is independently mockable
class ShopApi
  def user(id) = connection.get("/users/#{id}")
  def orders(user_id) = connection.get("/users/#{user_id}/orders")
  def create_order(data) = connection.post("/orders", data)
end

# In a spec
api = instance_double(ShopApi, user: { id: 1, name: "Alice" })

# BAD: Mocking requires conditional logic inside the mock
class ShopApi
  def fetch(endpoint, **options) = connection.request(endpoint, **options)
end

# In a spec
api = instance_double(ShopApi)
allow(api).to receive(:fetch) do |endpoint|
  case endpoint
  when "/users/1" then { id: 1, name: "Alice" }
  when "/users/1/orders" then []
  end
end
```

The SDK approach means:
- Each mock returns one specific shape
- No conditional logic in test setup
- Easier to see which endpoints a test exercises
- `instance_double` checks the method name and arguments for each endpoint
