# Good and Bad Tests

## Good Tests

**Integration-style**: Test through real interfaces, not mocks of internal parts.

```ruby
# GOOD: Tests observable behavior
it "confirms the order when the cart is valid" do
  cart = Cart.new
  cart.add(product)

  result = Checkout.new(cart:, payment_method:).call

  expect(result.status).to eq("confirmed")
end
```

Characteristics:

- Tests behavior users/callers care about
- Uses public API only
- Survives internal refactors
- Describes WHAT, not HOW
- One logical assertion per test

## Test Names

Write names in English. Say who does what, on which screen, and what happens, so that nobody has to open the code.

```ruby
# BAD: Register what? What happens?
it "can register"
# GOOD
it "sends a confirmation email when a visitor creates an account on the sign-up page"

# BAD: Which user? Denied how?
it "denies unconfirmed users"
# GOOD
it "returns a new user to the sign-in page when they sign in before opening the confirmation link"

# BAD: Which three operations? What limit?
it "stops after the other three operations"
# GOOD: States the rule itself
it "limits password resets, confirmation resends, email changes, and sign-ups to 3 per hour in total for the same address"
```

## Bad Tests

**Implementation-detail tests**: Coupled to internal structure.

```ruby
# BAD: Tests implementation details
it "calls PaymentService#process" do
  payment_service = instance_double(PaymentService, process: true)
  allow(PaymentService).to receive(:new).and_return(payment_service)

  Checkout.new(cart:, payment_method:).call

  expect(payment_service).to have_received(:process).with(cart.total)
end
```

Red flags:

- Mocking internal collaborators
- Testing private methods
- Asserting on call counts/order
- Test breaks when refactoring without behavior change
- Test name describes HOW not WHAT
- Verifying through external means instead of interface

```ruby
# BAD: Bypasses interface to verify
it "saves the user to the database" do
  Users.create(name: "Alice")

  row = ActiveRecord::Base.connection.select_one("SELECT * FROM users WHERE name = 'Alice'")
  expect(row).to be_present
end

# GOOD: Verifies through interface
it "makes the created user retrievable" do
  user = Users.create(name: "Alice")

  expect(Users.find(user.id).name).to eq("Alice")
end
```

**Tautological tests**: Expected value restates the implementation, so the test passes by construction.

```ruby
# BAD: Expected value is recomputed the way the code computes it
it "sums the line items" do
  items = [ { price: 10 }, { price: 5 } ]
  expected = items.sum { |item| item[:price] }

  expect(calculate_total(items)).to eq(expected)
end

# GOOD: Expected value is an independent, known literal
it "sums the line items" do
  expect(calculate_total([ { price: 10 }, { price: 5 } ])).to eq(15)
end
```
