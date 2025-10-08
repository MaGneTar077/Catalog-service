# Catalog-service
This repository contains the lambdas responsible for managing the service catalog.

## 🚀 Functionality

- **POST /catalog** → Upload a CSV or Excel file, save it to S3, and then upload the data to Redis.
- **GET /catalog** → Query Redis to return the list of available services.

## 🧠 Included Lambdas:

### 1️⃣ UploadCatalogLambda
- Receive the file (CSV/Excel) from the client or Postman.
- Save it to an S3 bucket.
- Read the file and save the information to **Redis**.
- Use parallelism to upload data to Redis faster.

### 2️⃣ GetCatalogLambda
- Query Redis to return all services.
- Returns a JSON array of service type objects.
