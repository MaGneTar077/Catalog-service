package org.example;

import com.amazonaws.services.lambda.runtime.Context;
import com.amazonaws.services.lambda.runtime.RequestHandler;
import com.amazonaws.services.lambda.runtime.events.APIGatewayProxyRequestEvent;
import com.amazonaws.services.lambda.runtime.events.APIGatewayProxyResponseEvent;
import com.amazonaws.services.s3.AmazonS3;
import com.amazonaws.services.s3.AmazonS3ClientBuilder;
import com.fasterxml.jackson.databind.ObjectMapper;

import java.io.File;
import java.io.FileOutputStream;
import java.util.Base64;
import java.util.Map;

public class UploadCatalogHandler implements RequestHandler<APIGatewayProxyRequestEvent, APIGatewayProxyResponseEvent> {

    private static final AmazonS3 s3Client = AmazonS3ClientBuilder.defaultClient();
    private static final ObjectMapper mapper = new ObjectMapper();
    private static final String BUCKET = System.getenv("CATALOG_BUCKET");

    @Override
    public APIGatewayProxyResponseEvent handleRequest(APIGatewayProxyRequestEvent request, Context context) {

        APIGatewayProxyResponseEvent response = new APIGatewayProxyResponseEvent();

        try {
            Map<String, String> body = mapper.readValue(request.getBody(), Map.class);

            String fileName = body.getOrDefault("fileName", "catalog.csv");
            String fileContent = body.get("fileContent");

            byte[] fileBytes = Base64.getDecoder().decode(fileContent);

            File tempFile = File.createTempFile("catalog", ".csv");
            try (FileOutputStream fos = new FileOutputStream(tempFile)) {
                fos.write(fileBytes);
            }

            s3Client.putObject(BUCKET, fileName, tempFile);

            response.setStatusCode(200);
            response.setBody("{\"message\":\"Archivo cargado correctamente en S3. Se procesará automáticamente.\"}");
        } catch (Exception e) {
            context.getLogger().log("Error al subir archivo: " + e.getMessage());
            response.setStatusCode(500);
            response.setBody("{\"error\":\"" + e.getMessage() + "\"}");
        }

        response.setHeaders(Map.of(
                "Access-Control-Allow-Origin", "*",
                "Access-Control-Allow-Methods", "POST, OPTIONS",
                "Access-Control-Allow-Headers", "Content-Type,Authorization"
        ));

        return response;
    }
}
