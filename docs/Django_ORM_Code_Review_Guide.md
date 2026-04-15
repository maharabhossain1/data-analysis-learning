# Django ORM & Backend API Code Review Guide
> A complete reference for spotting bugs, anti-patterns, and design mistakes during code review — covering ORM, REST API, security, performance, and system design.

---

## 1. `null=True` vs `blank=True` — The Most Misunderstood Pair

These two are completely different things. Mixing them up is the #1 Django schema bug.

| Option | Where it applies | What it controls |
|---|---|---|
| `null=True` | **Database** | Allows `NULL` in the DB column |
| `blank=True` | **Django forms & serializers** | Allows empty value in validation |

### The Mental Model

```
blank=True  →  "Django won't complain if you leave this empty in a form/serializer"
null=True   →  "The database will store NULL instead of requiring a value"
```

---

### Case 1: `null=True` without `blank=True`

```python
class Article(models.Model):
    subtitle = models.CharField(max_length=200, null=True)  # BUG
```

**Problem:** The DB allows NULL, but Django forms/DRF serializers will still reject an empty string.
You can save `None` via ORM directly but users can never leave it blank through a form.
Almost never what you want for `CharField`.

---

### Case 2: `blank=True` without `null=True`

```python
class Article(models.Model):
    subtitle = models.CharField(max_length=200, blank=True)  # CORRECT for strings
```

**Why this is correct for strings:**
Django stores empty string `""` in the DB, not NULL. The DB column is NOT NULL.
Forms/serializers allow empty input. This is the Django convention for optional string fields.

---

### Case 3: `null=True, blank=True` on `CharField` / `TextField`

```python
class Article(models.Model):
    subtitle = models.CharField(max_length=200, null=True, blank=True)  # TWO EMPTY STATES
```

**Problem:** Now you have two representations of "nothing": `NULL` and `""`.
Queries like `Article.objects.filter(subtitle="")` miss the NULLs.
`Article.objects.filter(subtitle__isnull=True)` misses the empty strings.
**Only use this if you need to distinguish "never provided" from "explicitly set to empty"** — rare.

---

### Case 4: When `null=True` IS correct

```python
# Non-string fields — there is no empty equivalent, so NULL is needed
class Order(models.Model):
    shipped_at = models.DateTimeField(null=True, blank=True)   # CORRECT
    discount    = models.DecimalField(max_digits=10, decimal_places=2, null=True, blank=True)  # CORRECT
    metadata    = models.JSONField(null=True, blank=True)       # CORRECT

# ForeignKey — the relationship may not exist
class Comment(models.Model):
    parent = models.ForeignKey('self', null=True, blank=True, on_delete=models.SET_NULL)  # CORRECT
```

For `IntegerField`, `DateField`, `ForeignKey`, `JSONField` — there is no "empty string" concept, so `null=True` is required.

---

### Quick Decision Table

| Field Type | Optional? | Correct setting |
|---|---|---|
| `CharField`, `TextField` | Yes | `blank=True` only |
| `CharField`, `TextField` | No | neither |
| `IntegerField`, `DecimalField`, `FloatField` | Yes | `null=True, blank=True` |
| `DateField`, `DateTimeField` | Yes | `null=True, blank=True` |
| `BooleanField` | Yes | Use `NullBooleanField` or `null=True` |
| `ForeignKey` | Yes | `null=True, blank=True` |
| `JSONField` | Yes | `null=True, blank=True` |
| `EmailField`, `URLField` | Yes | `blank=True` only |

---

### Code Review Red Flags

```python
# RED FLAG 1: null=True on a CharField with no reason
name = models.CharField(max_length=100, null=True)

# RED FLAG 2: null=True, blank=True on CharField without a good reason
# (two states for "empty")
title = models.CharField(max_length=100, null=True, blank=True)

# RED FLAG 3: DateTimeField without null=True when it's optional
completed_at = models.DateTimeField(blank=True)  # Will crash on save

# RED FLAG 4: required ForeignKey that should be optional
owner = models.ForeignKey(User, on_delete=models.CASCADE)
# (what happens when user is deleted? cascade deletes orders — probably wrong)
```

---

## 2. `on_delete` Bugs on ForeignKey

Every `ForeignKey` and `OneToOneField` requires `on_delete`. Wrong choice = silent data corruption or unexpected crashes.

```python
# Options and what they do:
CASCADE      # Delete child when parent deleted — DANGEROUS if not intended
SET_NULL     # Set FK to NULL (requires null=True)
SET_DEFAULT  # Set FK to default value
PROTECT      # Raise error if parent has children — prevents accidental deletion
RESTRICT     # Like PROTECT but more nuanced (checks related objects transitively)
DO_NOTHING   # Do nothing in Django — may cause DB integrity error
```

### Common Bugs

```python
# BUG: CASCADE on critical data
class Order(models.Model):
    user = models.ForeignKey(User, on_delete=models.CASCADE)
    # Deleting a user silently deletes all their orders — probably wrong

# CORRECT:
    user = models.ForeignKey(User, on_delete=models.PROTECT)
    # Or SET_NULL if orders should survive user deletion

# BUG: SET_NULL without null=True
class Post(models.Model):
    author = models.ForeignKey(User, on_delete=models.SET_NULL)  # DB error — column is NOT NULL

# CORRECT:
    author = models.ForeignKey(User, null=True, on_delete=models.SET_NULL)
```

---

## 3. N+1 Query Problems

The most common performance bug. Happens when you loop over a queryset and access a related object inside the loop.

### Detection Pattern

```python
# BUG: N+1
posts = Post.objects.all()          # 1 query
for post in posts:
    print(post.author.name)         # 1 query per post = N queries total
```

```python
# FIX: select_related for ForeignKey / OneToOneField (JOIN)
posts = Post.objects.select_related('author').all()

# FIX: prefetch_related for ManyToMany / reverse FK (separate IN query)
posts = Post.objects.prefetch_related('tags', 'comments').all()
```

### Nested N+1 (Harder to Spot)

```python
# BUG: 3 levels deep
for order in Order.objects.all():
    for item in order.items.all():        # N queries
        print(item.product.name)          # N*M queries

# FIX:
Order.objects.prefetch_related('items__product')
```

### N+1 in Serializers (DRF)

```python
# BUG: DRF serializer field accessing related object
class OrderSerializer(serializers.ModelSerializer):
    customer_name = serializers.CharField(source='customer.name')  # N+1 if no select_related

# FIX: in the view
queryset = Order.objects.select_related('customer')
```

### N+1 in Properties

```python
# BUG: property that hits DB
class Post(models.Model):
    @property
    def comment_count(self):
        return self.comments.count()  # 1 query per post

# FIX: annotate in queryset
Post.objects.annotate(comment_count=Count('comments'))
```

### Code Review Checklist for N+1

- [ ] Any loop over a queryset that accesses `.related_object`?
- [ ] Any serializer field using `source='fk.field'`?
- [ ] Any `@property` on a model that runs `.filter()`, `.count()`, `.exists()`?
- [ ] Viewset `get_queryset()` missing `select_related` / `prefetch_related`?

---

## 4. Race Conditions

Happen when two requests read-then-write the same data concurrently.

### Pattern 1: Read-Modify-Write Without Lock

```python
# BUG: Classic race condition
account = Account.objects.get(id=account_id)
account.balance -= amount          # read
account.save()                     # write — another request may have changed balance between read and write

# FIX: atomic F() expression (single DB operation)
from django.db.models import F
Account.objects.filter(id=account_id).update(balance=F('balance') - amount)

# FIX: select_for_update() if you need to read and validate before writing
from django.db import transaction

with transaction.atomic():
    account = Account.objects.select_for_update().get(id=account_id)
    if account.balance >= amount:
        account.balance -= amount
        account.save()
```

### Pattern 2: Double Creation

```python
# BUG: check-then-create race
if not UserProfile.objects.filter(user=user).exists():
    UserProfile.objects.create(user=user)  # another request may create between exists() and create()

# FIX: get_or_create (atomic at DB level with unique constraint)
profile, created = UserProfile.objects.get_or_create(user=user)
```

### Pattern 3: Missing Unique Constraint

```python
# BUG: get_or_create without unique constraint is not safe
class Membership(models.Model):
    user = models.ForeignKey(User, on_delete=models.CASCADE)
    group = models.ForeignKey(Group, on_delete=models.CASCADE)
    # No unique_together — get_or_create can create duplicates under concurrency

# FIX: add constraint
class Meta:
    unique_together = [('user', 'group')]
    # or: UniqueConstraint(fields=['user', 'group'], name='unique_membership')
```

### Code Review Checklist for Race Conditions

- [ ] Any `.get()` followed by `.save()` without `select_for_update()`?
- [ ] Any `if not .exists(): .create()`?
- [ ] Any counter update via `obj.count += 1; obj.save()`?
- [ ] Any `get_or_create` without a corresponding unique constraint?

---

## 5. Idempotency Issues

An idempotent operation produces the same result whether called once or multiple times.

### Common Violations

```python
# BUG: non-idempotent create endpoint
# POST /api/orders/ called twice creates two orders
def create_order(request):
    order = Order.objects.create(**data)
    return Response(OrderSerializer(order).data)

# FIX: use a client-provided idempotency key
class Order(models.Model):
    idempotency_key = models.CharField(max_length=64, unique=True)

def create_order(request):
    key = request.headers.get('Idempotency-Key')
    order, created = Order.objects.get_or_create(
        idempotency_key=key,
        defaults={...data}
    )
    return Response(OrderSerializer(order).data)
```

```python
# BUG: double deduction
def process_payment(payment_id):
    payment = Payment.objects.get(id=payment_id)
    charge_card(payment.amount)          # charged
    payment.status = 'completed'
    payment.save()
    # If crash happens here, job retries and charges again

# FIX: check status first
def process_payment(payment_id):
    with transaction.atomic():
        payment = Payment.objects.select_for_update().get(id=payment_id)
        if payment.status == 'completed':
            return  # already processed
        charge_card(payment.amount)
        payment.status = 'completed'
        payment.save()
```

---

## 6. Missing DB-Level Constraints

Django validation runs in Python but NOT at the DB level unless you add constraints. This matters because:
- Bulk operations (`bulk_create`, `update`) skip model validation
- Direct DB access bypasses Django entirely
- Race conditions slip through Python-level checks

```python
# BAD: only Python-level validation
class Product(models.Model):
    price = models.DecimalField(max_digits=10, decimal_places=2)

    def clean(self):
        if self.price < 0:
            raise ValidationError("Price cannot be negative")  # bypassed by bulk_create

# GOOD: DB constraint too
from django.db.models import Q, CheckConstraint

class Meta:
    constraints = [
        CheckConstraint(check=Q(price__gte=0), name='price_non_negative'),
        UniqueConstraint(fields=['sku'], name='unique_sku'),
    ]
```

---

## 7. Missing or Wrong Indexes

### Missing Index on ForeignKey

Django auto-creates an index on `ForeignKey` columns, but NOT on fields you filter/order by frequently.

```python
# Slow query: filtering by status without index
Order.objects.filter(status='pending').order_by('-created_at')

# FIX: add index
class Order(models.Model):
    status = models.CharField(max_length=20, db_index=True)
    created_at = models.DateTimeField(auto_now_add=True, db_index=True)

    class Meta:
        indexes = [
            models.Index(fields=['status', '-created_at'], name='order_status_created_idx'),
        ]
```

### Unique Constraint vs `unique=True`

```python
# Simple unique on one field:
email = models.EmailField(unique=True)

# Composite unique:
class Meta:
    constraints = [
        UniqueConstraint(fields=['user', 'date'], name='unique_user_date')
    ]
    # NOT unique_together — that's deprecated style
```

---

## 8. Transaction Scope Mistakes

```python
# BUG: DB write + external side effect in same "transaction"
def create_user(data):
    user = User.objects.create(**data)
    send_welcome_email(user.email)   # if email fails, user is created but email never sent
                                     # if rolled back after email sent, email is a lie

# FIX: on_commit hook — runs ONLY after transaction commits
from django.db import transaction

def create_user(data):
    with transaction.atomic():
        user = User.objects.create(**data)
        transaction.on_commit(lambda: send_welcome_email.delay(user.email))
```

```python
# BUG: large transaction holding lock too long
with transaction.atomic():
    orders = Order.objects.select_for_update().filter(status='pending')
    for order in orders:
        call_external_payment_api(order)   # external call inside transaction — holds DB lock
        order.status = 'paid'
        order.save()

# FIX: do external calls outside transaction
orders = list(Order.objects.filter(status='pending'))
for order in orders:
    result = call_external_payment_api(order)
    with transaction.atomic():
        Order.objects.filter(id=order.id, status='pending').update(status='paid')
```

---

## 9. Queryset Evaluation Traps

```python
# TRAP 1: Queryset is lazy — not evaluated until iterated
qs = Order.objects.filter(status='pending')
# Nothing hits DB yet

# TRAP 2: Counting wrong
# BAD — loads all objects into memory
count = len(Order.objects.all())
# GOOD
count = Order.objects.count()

# TRAP 3: exists() vs filter() vs get()
# BAD — loads full object just to check existence
if Order.objects.filter(id=order_id).first():
    ...
# GOOD
if Order.objects.filter(id=order_id).exists():
    ...

# TRAP 4: .get() vs .filter().first()
Order.objects.get(id=order_id)          # raises DoesNotExist AND MultipleObjectsReturned
Order.objects.filter(id=order_id).first()  # returns None if not found

# TRAP 5: Queryset caching
qs = Order.objects.filter(status='pending')
for order in qs:   # evaluates and caches
    ...
for order in qs:   # uses cache — same result even if DB changed
    ...
```

---

## 10. `bulk_create` / `bulk_update` Gotchas

```python
# bulk_create skips:
# - model .save()
# - pre_save / post_save signals
# - model validation (full_clean)

Order.objects.bulk_create(orders)  # no signals, no validation

# bulk_create with ignore_conflicts hides ALL errors — use carefully
Order.objects.bulk_create(orders, ignore_conflicts=True)

# bulk_update requires specifying fields
Order.objects.bulk_update(orders, fields=['status', 'updated_at'])

# update() skips signals too
Order.objects.filter(status='pending').update(status='cancelled')  # no post_save signal
```

---

## 11. API Design Issues in DRF

### Wrong Status Codes

```python
# BUG: returning 200 for resource creation
return Response(data, status=200)       # should be 201

# BUG: returning 200 for delete
return Response(status=200)             # should be 204 No Content

# BUG: returning 500 for client error
return Response({'error': 'not found'}, status=500)  # should be 404
```

### Client Error Over-Prediction

```python
# BUG: catching all exceptions as client errors
try:
    result = some_operation()
except Exception as e:
    return Response({'error': str(e)}, status=400)   # 400 means CLIENT made a mistake
    # Internal bugs will look like client errors — hides real issues

# CORRECT:
try:
    result = some_operation()
except ValidationError as e:
    return Response({'error': str(e)}, status=400)  # only catch known client errors
except SomeBusinessLogicError as e:
    return Response({'error': str(e)}, status=422)
# Let unexpected exceptions bubble up as 500
```

### Serializer Validation vs Model Validation

```python
# BUG: validation only in serializer, not in model
class OrderSerializer(serializers.ModelSerializer):
    def validate_amount(self, value):
        if value <= 0:
            raise serializers.ValidationError("Amount must be positive")
        return value
# Direct ORM calls bypass this validation

# CORRECT: validate in model too
class Order(models.Model):
    class Meta:
        constraints = [CheckConstraint(check=Q(amount__gt=0), name='amount_positive')]
```

---

## 12. Soft Delete Mistakes

```python
class SoftDeleteModel(models.Model):
    deleted_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        abstract = True

# BUG: default manager returns soft-deleted objects
Order.objects.all()  # includes deleted orders

# FIX: custom manager
class ActiveManager(models.Manager):
    def get_queryset(self):
        return super().get_queryset().filter(deleted_at__isnull=True)

class Order(SoftDeleteModel):
    objects = ActiveManager()
    all_objects = models.Manager()  # access all including deleted

# BUG: unique constraint broken by soft delete
class Product(models.Model):
    sku = models.CharField(unique=True)
    deleted_at = models.DateTimeField(null=True)
    # If you soft-delete a product with sku='ABC' and create a new one, constraint fires

# FIX: conditional unique constraint
class Meta:
    constraints = [
        UniqueConstraint(
            fields=['sku'],
            condition=Q(deleted_at__isnull=True),
            name='unique_active_sku'
        )
    ]
```

---

## 13. Quick Reference: Code Review Checklist

### Schema Design
- [ ] `CharField`/`TextField` optional? → `blank=True` only (NOT `null=True`)
- [ ] Non-string optional field? → `null=True, blank=True`
- [ ] `ForeignKey` on_delete is appropriate for the data's business rules?
- [ ] `SET_NULL` has `null=True` on the field?
- [ ] Composite unique enforced at DB level (not just Python)?
- [ ] `CheckConstraint` for fields with business rules (price >= 0, etc.)?
- [ ] Indexes on fields used in `filter()`, `order_by()`, `get()`?

### Queries
- [ ] Any loop accessing `.related_object`? → needs `select_related` / `prefetch_related`
- [ ] Any `len(queryset)` instead of `.count()`?
- [ ] Any `.get()` without try/except `DoesNotExist`?
- [ ] Any counter update via `obj.count += 1; obj.save()`? → use `F()`
- [ ] Any `if not .exists(): .create()`? → use `get_or_create`

### Transactions & Concurrency
- [ ] Any `select_for_update()` outside `transaction.atomic()`?
- [ ] External API calls inside `transaction.atomic()`?
- [ ] Celery tasks / emails triggered before `transaction.on_commit()`?
- [ ] `get_or_create` without a corresponding unique constraint?

### API
- [ ] POST creates return 201?
- [ ] DELETE returns 204?
- [ ] Client errors (validation) return 4xx not 5xx?
- [ ] Are all exceptions caught as 400? (hides bugs)
- [ ] Is validation only in serializer (not model)?

---

## 14. REST API Design — Resource Naming & URL Structure

### Wrong URL Patterns

```
# BAD — verb in URL (REST uses HTTP method as the verb)
POST /api/createOrder
GET  /api/getOrders
POST /api/deleteUser/5
POST /api/updateProduct

# GOOD — noun-based resources
POST   /api/orders/          # create
GET    /api/orders/          # list
GET    /api/orders/{id}/     # retrieve
PATCH  /api/orders/{id}/     # partial update
PUT    /api/orders/{id}/     # full update
DELETE /api/orders/{id}/     # delete
```

### Nested Resources — When and How Deep

```
# GOOD — one level of nesting for ownership
GET /api/orders/{order_id}/items/          # items belonging to an order
POST /api/orders/{order_id}/items/

# BAD — too deep (hard to maintain, URLs get unwieldy)
GET /api/users/{user_id}/orders/{order_id}/items/{item_id}/reviews/

# FIX — flatten deep nesting using query params
GET /api/reviews/?item_id={item_id}
```

### Actions That Don't Fit CRUD

```
# For non-CRUD actions, use sub-resources or action verbs as a last resort
POST /api/orders/{id}/cancel/     # acceptable — "cancel" is a state transition
POST /api/orders/{id}/refund/
POST /api/payments/{id}/retry/

# NOT this — it's REST-ish enough but avoid generic "action" endpoints
POST /api/orders/{id}/action/   { "type": "cancel" }  # bad — RPC over REST
```

### Query Parameters vs Path Parameters

```
# Path param = identifies a specific resource
GET /api/orders/123/

# Query param = filtering, sorting, pagination, optional modifiers
GET /api/orders/?status=pending&user_id=5&ordering=-created_at&page=2

# BUG: filtering via path that should be query param
GET /api/orders/pending/        # "pending" is a filter, not a resource identity
```

---

## 15. HTTP Status Codes — Complete Reference for Code Review

```
200 OK           → successful GET, PATCH, PUT
201 Created      → successful POST that creates a resource
204 No Content   → successful DELETE or action with no response body
400 Bad Request  → client sent invalid data (validation errors)
401 Unauthorized → not authenticated (no or invalid token)
403 Forbidden    → authenticated but not allowed (no permission)
404 Not Found    → resource doesn't exist
405 Method Not Allowed → HTTP method not supported on this endpoint
409 Conflict     → state conflict (duplicate, already exists, wrong state transition)
410 Gone         → resource existed but was permanently deleted
422 Unprocessable Entity → input is syntactically valid but semantically wrong
429 Too Many Requests → rate limit hit
500 Internal Server Error → unexpected server-side bug
503 Service Unavailable → server is down or overloaded
```

### Most Common Wrong Status Code Bugs

```python
# BUG: returning 400 for "not found"
return Response({'error': 'Order not found'}, status=400)   # should be 404

# BUG: returning 200 for failed operation
return Response({'success': False, 'error': 'Payment failed'}, status=200)
# Client has to parse body to detect failure — breaks standard error handling

# BUG: returning 403 when user is not logged in
# 401 = "I don't know who you are"
# 403 = "I know who you are, but you can't do this"

# BUG: 500 for business logic failure
try:
    order.cancel()
except OrderAlreadyCancelled:
    return Response({'error': 'Already cancelled'}, status=500)  # should be 409

# BUG: 201 without Location header
return Response(data, status=201)
# GOOD:
response = Response(data, status=201)
response['Location'] = f'/api/orders/{order.id}/'
return response
```

---

## 16. Authentication & Authorization

### Authentication vs Authorization

```
Authentication = Who are you?    → 401 if wrong
Authorization  = Can you do this? → 403 if not allowed
```

### Common Auth Bugs

```python
# BUG 1: Missing authentication on sensitive endpoint
class OrderViewSet(viewsets.ModelViewSet):
    queryset = Order.objects.all()
    # No permission_classes — anyone can access

# FIX:
from rest_framework.permissions import IsAuthenticated

class OrderViewSet(viewsets.ModelViewSet):
    permission_classes = [IsAuthenticated]

# BUG 2: Object-level permission missing (IDOR — Insecure Direct Object Reference)
class OrderDetailView(APIView):
    def get(self, request, order_id):
        order = Order.objects.get(id=order_id)  # Any authenticated user can see any order!
        return Response(OrderSerializer(order).data)

# FIX: filter by owner
def get(self, request, order_id):
    order = get_object_or_404(Order, id=order_id, user=request.user)
    return Response(OrderSerializer(order).data)

# BUG 3: Admin-only logic checked in Python but not at query level
def get_queryset(self):
    if request.user.is_staff:
        return Order.objects.all()
    return Order.objects.filter(user=request.user)
# This is correct! But a common bug is forgetting the filter for non-staff
```

### IDOR Pattern — The Most Common Auth Bug

```python
# IDOR (Insecure Direct Object Reference) — user accesses another user's data
# BAD:
GET /api/invoices/456/   # user knows to change 456 to 457 to see someone else's invoice

# Symptoms in code:
Invoice.objects.get(id=invoice_id)          # no user check
Invoice.objects.filter(id=invoice_id).first() # no user check

# FIX:
Invoice.objects.get(id=invoice_id, user=request.user)           # raises 404, not 403
Invoice.objects.filter(id=invoice_id, organization=request.user.org)
```

### JWT / Token Mistakes

```python
# BUG: sensitive data in JWT payload
# JWT is base64 encoded (NOT encrypted) — anyone can decode it
payload = {
    'user_id': user.id,
    'email': user.email,
    'password_hash': user.password,   # NEVER put this in JWT
    'role': 'admin',                  # can be tampered if signature not verified
}

# BUG: long-lived tokens without refresh
# Access tokens should be short-lived (15 min - 1 hour)
# Use refresh tokens for long sessions

# BUG: not checking token expiry
# Always use a library that validates 'exp' claim automatically
```

---

## 17. Serializer Design Mistakes

### Mass Assignment (Over-Posting)

```python
# BUG: accepting all fields including sensitive ones
class UserSerializer(serializers.ModelSerializer):
    class Meta:
        model = User
        fields = '__all__'   # user can POST is_staff=True, is_superuser=True

# FIX: whitelist fields explicitly
class UserSerializer(serializers.ModelSerializer):
    class Meta:
        model = User
        fields = ['id', 'username', 'email', 'first_name', 'last_name']
        read_only_fields = ['id', 'created_at']
```

### Read vs Write Serializers

```python
# BUG: one serializer for both read and write when shapes differ
class OrderSerializer(serializers.ModelSerializer):
    user = UserSerializer()   # nested output is great for reads...
    # ...but now POST /api/orders/ expects full nested user object, not just user_id

# FIX: separate serializers
class OrderReadSerializer(serializers.ModelSerializer):
    user = UserSerializer(read_only=True)

class OrderWriteSerializer(serializers.ModelSerializer):
    user_id = serializers.PrimaryKeyRelatedField(
        queryset=User.objects.all(), source='user'
    )

# In viewset:
def get_serializer_class(self):
    if self.action in ['create', 'update', 'partial_update']:
        return OrderWriteSerializer
    return OrderReadSerializer
```

### Validation Order and Cross-Field Validation

```python
# Field-level validate_<field> runs before object-level validate()
class BookingSerializer(serializers.ModelSerializer):
    def validate_check_out(self, value):
        # Only validates check_out alone — can't access check_in here
        return value

    def validate(self, data):
        # Object-level — both fields available
        if data['check_out'] <= data['check_in']:
            raise serializers.ValidationError("Check-out must be after check-in")
        return data
```

### Serializer Performance

```python
# BUG: SerializerMethodField hitting DB per object
class OrderSerializer(serializers.ModelSerializer):
    item_count = serializers.SerializerMethodField()

    def get_item_count(self, obj):
        return obj.items.count()   # 1 query per order = N+1

# FIX: annotate in view queryset
Order.objects.annotate(item_count=Count('items'))

# Then use:
item_count = serializers.IntegerField(read_only=True)
```

---

## 18. ViewSet & APIView Patterns

### ViewSet Action Routing

```python
# ModelViewSet gives you all 5 actions:
# list, create, retrieve, update, partial_update, destroy

# BUG: exposing destroy when you shouldn't (e.g., Orders should never be hard deleted)
class OrderViewSet(viewsets.ModelViewSet):
    pass  # now DELETE /api/orders/5/ deletes the order permanently

# FIX: restrict methods
from rest_framework.mixins import ListModelMixin, CreateModelMixin, RetrieveModelMixin
from rest_framework.viewsets import GenericViewSet

class OrderViewSet(ListModelMixin, CreateModelMixin, RetrieveModelMixin, GenericViewSet):
    pass  # no update, no delete
```

### `get_queryset` — The Most Important Method

```python
# ALWAYS override get_queryset for user-scoped data
class OrderViewSet(viewsets.ModelViewSet):

    # BUG: class-level queryset is evaluated at startup and shared
    queryset = Order.objects.filter(user=request.user)  # request not available here — crashes

    # CORRECT:
    def get_queryset(self):
        return Order.objects.filter(user=self.request.user).select_related('items')
```

### `perform_create` for Auto-Setting Fields

```python
# BUG: expecting client to send user_id
class OrderViewSet(viewsets.ModelViewSet):
    def create(self, request):
        data = request.data  # client sends user: 5 — IDOR risk
        serializer = OrderSerializer(data=data)
        serializer.save()

# CORRECT: inject server-side values
def perform_create(self, serializer):
    serializer.save(user=self.request.user, created_by_ip=self.request.META['REMOTE_ADDR'])
```

### Pagination

```python
# BUG: no pagination on list endpoints
class ProductViewSet(viewsets.ModelViewSet):
    queryset = Product.objects.all()  # returns ALL products — could be millions

# FIX: set pagination globally or per-view
# settings.py:
REST_FRAMEWORK = {
    'DEFAULT_PAGINATION_CLASS': 'rest_framework.pagination.PageNumberPagination',
    'PAGE_SIZE': 50,
}

# Or per-view:
class ProductViewSet(viewsets.ModelViewSet):
    pagination_class = PageNumberPagination

# BUG: offset pagination on large tables
# PROBLEM: SELECT * FROM products OFFSET 100000 LIMIT 50 is slow — DB scans 100,000 rows

# FIX: cursor-based pagination for large/append-only datasets
from rest_framework.pagination import CursorPagination

class OrderCursorPagination(CursorPagination):
    ordering = '-created_at'
    page_size = 50
```

---

## 19. Filtering, Searching, Ordering

```python
# BUG: manual filtering is verbose and inconsistent
def get_queryset(self):
    qs = Order.objects.all()
    status = self.request.query_params.get('status')
    if status:
        qs = qs.filter(status=status)
    # ... 20 more manual filters

# BETTER: use django-filter
from django_filters.rest_framework import DjangoFilterBackend
from rest_framework.filters import SearchFilter, OrderingFilter

class OrderViewSet(viewsets.ModelViewSet):
    filter_backends = [DjangoFilterBackend, SearchFilter, OrderingFilter]
    filterset_fields = ['status', 'user']
    search_fields = ['reference_number', 'user__email']
    ordering_fields = ['created_at', 'total_amount']
    ordering = ['-created_at']  # default ordering

# BUG: allowing ordering on non-indexed fields
# If user can ORDER BY any field, they can force slow full-table scans
# Only include indexed fields in ordering_fields
```

---

## 20. Caching Mistakes

### What to Cache and What Not To

```python
# GOOD candidates for caching:
# - Configuration / settings rarely changed
# - Public product listings
# - Aggregated stats (total orders today)
# - Results of expensive computations

# BAD candidates:
# - User-specific data in shared cache (security risk)
# - Highly volatile data (stock levels, live prices)
# - Data that must be consistent (payment state)
```

### Cache Key Mistakes

```python
from django.core.cache import cache

# BUG: non-unique cache key — different users get same data
def get_orders(request):
    data = cache.get('orders')   # all users share this key!
    if not data:
        data = OrderSerializer(Order.objects.all(), many=True).data
        cache.set('orders', data, 300)
    return Response(data)

# FIX: include user scope in key
cache_key = f'orders:user:{request.user.id}:page:{page}'

# BUG: no cache invalidation after update
def update_order(request, order_id):
    order.save()
    # cache still has old data — no invalidation

# FIX:
cache.delete(f'orders:user:{request.user.id}')
```

### Cache Stampede (Thundering Herd)

```python
# BUG: cache expires, 1000 requests all miss and hit DB simultaneously
data = cache.get(key)
if not data:
    data = expensive_db_query()   # 1000 concurrent calls here
    cache.set(key, data, 300)

# FIX: use cache lock or stale-while-revalidate pattern
import time
from django.core.cache import cache

def get_with_lock(key, compute_fn, ttl=300):
    data = cache.get(key)
    if data is not None:
        return data
    lock_key = f'{key}:lock'
    if cache.add(lock_key, 1, 30):   # atomic add — only one process gets True
        try:
            data = compute_fn()
            cache.set(key, data, ttl)
        finally:
            cache.delete(lock_key)
    else:
        time.sleep(0.1)              # wait for lock holder to populate cache
        data = cache.get(key)
    return data
```

---

## 21. Background Tasks (Celery) Mistakes

### Task Not Idempotent

```python
# BUG: task that charges payment — if retried, charges twice
@app.task
def charge_customer(order_id):
    order = Order.objects.get(id=order_id)
    stripe.charge(order.amount)
    order.status = 'paid'
    order.save()

# FIX: check state before acting
@app.task
def charge_customer(order_id):
    with transaction.atomic():
        order = Order.objects.select_for_update().get(id=order_id)
        if order.status != 'pending':
            return   # already processed
        result = stripe.charge(order.amount)
        order.status = 'paid'
        order.charge_id = result.id
        order.save()
```

### Task Scheduled Before Transaction Commits

```python
# BUG: task runs before DB record exists
def create_order(request):
    order = Order.objects.create(...)
    send_confirmation_email.delay(order.id)   # task may run before commit!
    # If this is inside transaction.atomic(), order may not be visible yet

# FIX:
with transaction.atomic():
    order = Order.objects.create(...)
    transaction.on_commit(lambda: send_confirmation_email.delay(order.id))
```

### Passing Objects Instead of IDs to Tasks

```python
# BUG: serializing whole object — stale by the time task runs
@app.task
def process_order(order):   # order is pickled at time of .delay() call
    order.save()            # saves stale state, overwrites changes made after .delay()

# FIX: pass only ID, re-fetch inside task
@app.task
def process_order(order_id):
    order = Order.objects.get(id=order_id)  # fresh from DB
    order.save()
```

### Missing Task Error Handling

```python
# BUG: no retry logic for transient failures
@app.task
def sync_to_external_api(order_id):
    call_external_api(order_id)   # if API is down, task fails permanently

# FIX: configure retries with backoff
@app.task(
    bind=True,
    max_retries=3,
    default_retry_delay=60
)
def sync_to_external_api(self, order_id):
    try:
        call_external_api(order_id)
    except ExternalAPIError as exc:
        raise self.retry(exc=exc, countdown=2 ** self.request.retries * 60)
```

---

## 22. Security Vulnerabilities in Django/DRF

### SQL Injection via Raw Queries

```python
# BUG: raw SQL with string formatting
user_input = request.GET.get('name')
User.objects.raw(f"SELECT * FROM users WHERE name = '{user_input}'")  # SQL injection
# Input: '; DROP TABLE users; --

# BUG: extra() with unsanitized input
Order.objects.extra(where=[f"status = '{user_input}'"])  # vulnerable

# SAFE: parameterized queries
User.objects.raw("SELECT * FROM users WHERE name = %s", [user_input])
User.objects.filter(name=user_input)  # ORM is always safe
```

### Exposed Sensitive Data in API Responses

```python
# BUG: serializer exposes sensitive fields
class UserSerializer(serializers.ModelSerializer):
    class Meta:
        model = User
        fields = '__all__'  # exposes password hash, auth tokens, internal flags

# BUG: including internal IDs that reveal scale or sequencing
{"id": 1547}  # tells competitor you have 1547 orders

# FIX: use UUIDs as public identifiers
import uuid

class Order(models.Model):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
```

### Mass Assignment via Partial Update

```python
# BUG: PATCH endpoint with no field restriction
class UserViewSet(viewsets.ModelViewSet):
    serializer_class = UserSerializer  # if serializer has is_staff, user can elevate themselves

# FIX: different serializers for different actions, or:
class UserUpdateSerializer(serializers.ModelSerializer):
    class Meta:
        model = User
        fields = ['first_name', 'last_name', 'email']  # only what users can change
```

### Path Traversal in File Operations

```python
# BUG: using user-provided filename directly
filename = request.data.get('filename')
with open(f'/uploads/{filename}', 'rb') as f:  # filename could be ../../etc/passwd
    ...

# FIX: use os.path.basename or validate against allowlist
import os
filename = os.path.basename(request.data.get('filename'))
```

---

## 23. File Upload Handling

```python
# BUG: no file size limit
class DocumentUploadView(APIView):
    def post(self, request):
        file = request.FILES['document']
        # No size check — 10GB file will be accepted

# FIX: validate size and type
MAX_UPLOAD_SIZE = 10 * 1024 * 1024  # 10MB

def post(self, request):
    file = request.FILES.get('document')
    if not file:
        return Response({'error': 'No file provided'}, status=400)
    if file.size > MAX_UPLOAD_SIZE:
        return Response({'error': 'File too large'}, status=400)
    allowed_types = ['image/jpeg', 'image/png', 'application/pdf']
    if file.content_type not in allowed_types:
        return Response({'error': 'File type not allowed'}, status=400)

# BUG: storing files with user-provided names (path traversal + overwrite)
def handle_upload(file):
    with open(f'uploads/{file.name}', 'wb') as f:  # dangerous
        ...

# FIX: generate safe unique name
import uuid, os

def handle_upload(file):
    ext = os.path.splitext(file.name)[1].lower()
    safe_name = f'{uuid.uuid4()}{ext}'
    # Store in cloud storage (S3) rather than local filesystem
```

---

## 24. API Versioning

```python
# Why version APIs: clients depend on your response shape.
# Without versioning, any breaking change breaks all clients.

# Option 1: URL versioning (most common, most explicit)
urlpatterns = [
    path('api/v1/', include('api.v1.urls')),
    path('api/v2/', include('api.v2.urls')),
]

# Option 2: Header versioning
# Accept: application/vnd.myapp.v2+json

# Option 3: Query param
# GET /api/orders/?version=2

# BUG: changing response shape without versioning
# Before: {"user": {"id": 1, "name": "John"}}
# After:  {"user_id": 1, "user_name": "John"}   ← breaks existing clients silently

# BUG: removing a field is a breaking change — add deprecation warnings first
# BUG: changing a field type is a breaking change (string → int)
# BUG: making an optional field required is a breaking change
```

---

## 25. Rate Limiting

```python
# BUG: no rate limiting — open to abuse and DoS
class LoginView(APIView):
    def post(self, request):
        # attacker can try millions of passwords

# FIX: DRF throttling
from rest_framework.throttling import AnonRateThrottle, UserRateThrottle

class LoginThrottle(AnonRateThrottle):
    rate = '5/minute'

class LoginView(APIView):
    throttle_classes = [LoginThrottle]

# settings.py global defaults
REST_FRAMEWORK = {
    'DEFAULT_THROTTLE_CLASSES': [
        'rest_framework.throttling.AnonRateThrottle',
        'rest_framework.throttling.UserRateThrottle'
    ],
    'DEFAULT_THROTTLE_RATES': {
        'anon': '100/hour',
        'user': '1000/hour'
    }
}

# BUG: throttling by IP only — easily bypassed with multiple IPs
# FIX: throttle by user account + IP combination for auth endpoints
```

---

## 26. Webhook Patterns & Mistakes

```python
# BUG: no signature verification — anyone can send fake webhooks
@csrf_exempt
def stripe_webhook(request):
    payload = request.body
    data = json.loads(payload)
    process_payment(data['payment_id'])   # trusting unverified data

# FIX: verify webhook signature
import hmac, hashlib

def stripe_webhook(request):
    signature = request.headers.get('Stripe-Signature')
    try:
        event = stripe.Webhook.construct_event(
            request.body, signature, settings.STRIPE_WEBHOOK_SECRET
        )
    except stripe.error.SignatureVerificationError:
        return HttpResponse(status=400)
    process_event.delay(event['id'], event['type'], event['data'])
    return HttpResponse(status=200)

# BUG: processing webhook synchronously — Stripe retries if response > 30s
# FIX: always return 200 immediately, process async via Celery

# BUG: not handling duplicate webhook delivery
# Webhooks are "at least once" — same event may arrive multiple times
# FIX: record processed event IDs
processed = WebhookEvent.objects.filter(event_id=event['id']).exists()
if not processed:
    WebhookEvent.objects.create(event_id=event['id'])
    process_event.delay(event['id'])
```

---

## 27. Django Settings & Configuration Mistakes

```python
# BUG: DEBUG=True in production
# Exposes full stack traces, SQL queries, local variable values to the world

# BUG: SECRET_KEY hardcoded in code
SECRET_KEY = 'django-insecure-abc123...'   # committed to git — rotate immediately

# FIX: always from environment
import os
SECRET_KEY = os.environ['DJANGO_SECRET_KEY']
# Or use django-environ / python-decouple

# BUG: ALLOWED_HOSTS = ['*'] in production
# Allows HTTP Host header injection

# BUG: CORS_ALLOW_ALL_ORIGINS = True in production
# Allows any website to make authenticated requests to your API

# BUG: database passwords in settings.py
DATABASES = {
    'default': {
        'PASSWORD': 'mypassword123',   # in version control
    }
}
```

---

## 28. Logging & Observability

```python
# BUG: no logging — impossible to debug production issues
def process_payment(order_id):
    charge_card(order.amount)   # if this fails silently, you'll never know

# FIX: structured logging at key points
import logging
logger = logging.getLogger(__name__)

def process_payment(order_id):
    logger.info('payment.started', extra={'order_id': order_id, 'amount': str(order.amount)})
    try:
        result = charge_card(order.amount)
        logger.info('payment.success', extra={'order_id': order_id, 'charge_id': result.id})
    except PaymentError as e:
        logger.error('payment.failed', extra={'order_id': order_id, 'error': str(e)})
        raise

# BUG: logging sensitive data
logger.info(f'User login: {user.email} with password {password}')   # NEVER log passwords, tokens, PII

# BUG: logging inside tight loops
for order in orders:
    logger.info(f'Processing order {order.id}')  # 100k log lines
```

---

## 29. `select_related` vs `prefetch_related` — When to Use Which

| Scenario | Use |
|---|---|
| `ForeignKey` or `OneToOneField` (forward) | `select_related` |
| `ForeignKey` reverse (one-to-many) | `prefetch_related` |
| `ManyToManyField` | `prefetch_related` |
| Deep chain (`order__user__profile`) | `select_related` if all FK, `prefetch_related` if M2M in chain |
| Custom queryset on related | `Prefetch()` object |

```python
# select_related → SQL JOIN (one query)
Order.objects.select_related('user', 'user__profile')

# prefetch_related → separate IN query (two queries total)
Order.objects.prefetch_related('items', 'tags')

# Prefetch with custom queryset
from django.db.models import Prefetch

Order.objects.prefetch_related(
    Prefetch('items', queryset=Item.objects.select_related('product').filter(is_active=True))
)

# BUG: using prefetch_related where select_related is better (and vice versa)
Order.objects.prefetch_related('user')  # unnecessary second query — user is FK, use select_related
Order.objects.select_related('items')  # will fail — items is reverse FK, use prefetch_related
```

---

## 30. Django ORM Anti-Patterns Summary Table

| Anti-Pattern | Problem | Fix |
|---|---|---|
| `null=True` on `CharField` | Two empty states | `blank=True` only |
| `on_delete=CASCADE` on important FK | Silent data loss | `PROTECT` or `SET_NULL` |
| Loop + `.related.all()` | N+1 queries | `prefetch_related` |
| `obj.count += 1; obj.save()` | Race condition | `F('count') + 1` |
| `if not exists(): create()` | Race condition | `get_or_create` |
| External call inside `atomic()` | Long DB lock | Move call outside |
| Email in `atomic()` without `on_commit` | Email on rollback | `transaction.on_commit` |
| `fields = '__all__'` | Mass assignment, data leak | Explicit field list |
| No pagination | Memory exhaustion | `PageNumberPagination` |
| Object in Celery task args | Stale data | Pass ID, re-fetch |
| Task without idempotency | Double processing on retry | Check state first |
| `.delay()` before `on_commit` | Task sees no DB record | Use `on_commit` |
| No `select_for_update` on balance | Race condition | Lock row first |
| `Order.objects.all()` in class body | Stale queryset | Override `get_queryset()` |
| `len(queryset)` | Loads all into memory | `.count()` |
| Raw SQL with f-string | SQL injection | Parameterized queries |
| No rate limiting on auth | Brute force risk | `AnonRateThrottle` |
| JWT with sensitive data | Data exposed | Minimal payload |
| IDOR: `get(id=id)` | Any user sees any data | `get(id=id, user=request.user)` |
| Catch-all `except Exception → 400` | Hides server bugs | Catch specific exceptions |

---

## 31. Complete Code Review Checklist

### Schema
- [ ] Optional `CharField`/`TextField` → `blank=True` only, no `null=True`
- [ ] Optional non-string field → `null=True, blank=True`
- [ ] `on_delete` makes sense for the business domain
- [ ] `SET_NULL` has matching `null=True`
- [ ] Composite uniqueness enforced at DB level (`UniqueConstraint`)
- [ ] Business rule constraints in `CheckConstraint`, not just Python
- [ ] Indexes on all filtered/ordered fields
- [ ] UUIDs as public-facing IDs (not sequential integers)

### Queries & Performance
- [ ] No loop accessing FK/M2M without `select_related`/`prefetch_related`
- [ ] `select_related` for FK (not `prefetch_related`)
- [ ] `prefetch_related` for reverse FK / M2M (not `select_related`)
- [ ] `SerializerMethodField` not hitting DB per object
- [ ] `.count()` not `len(queryset)`
- [ ] `.exists()` not `.filter().first()` for boolean checks
- [ ] List endpoints have pagination
- [ ] Ordering only on indexed fields

### Concurrency & Transactions
- [ ] No `count += 1; save()` → use `F()`
- [ ] No `if not exists(): create()` → use `get_or_create`
- [ ] `get_or_create` has a unique constraint backing it
- [ ] No external API calls inside `transaction.atomic()`
- [ ] Celery tasks triggered via `transaction.on_commit`
- [ ] Tasks are idempotent (check state before acting)
- [ ] Tasks take IDs not objects as arguments
- [ ] Tasks have retry logic with backoff

### Security
- [ ] No `fields = '__all__'` on writable serializers
- [ ] `get_queryset` filters by `request.user` for user-scoped data
- [ ] No IDOR: FK lookups include user/org scope
- [ ] No raw SQL with string formatting
- [ ] No sensitive data in logs
- [ ] File uploads: size limit, type allowlist, safe filename generation
- [ ] Webhook: signature verified before processing
- [ ] `SECRET_KEY` and credentials from environment, not hardcoded

### API Design
- [ ] URLs are noun-based, HTTP method is the verb
- [ ] POST → 201, DELETE → 204, validation error → 400, not found → 404
- [ ] 401 for unauthenticated, 403 for unauthorized (not swapped)
- [ ] State conflicts → 409
- [ ] No catch-all `except Exception → 400`
- [ ] Rate limiting on auth and expensive endpoints
- [ ] Pagination on all list endpoints
- [ ] API versioning strategy in place
- [ ] Breaking changes only in new version
