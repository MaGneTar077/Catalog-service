package org.example;

import com.amazonaws.services.lambda.runtime.Context;
import com.amazonaws.services.lambda.runtime.RequestHandler;
import com.amazonaws.services.lambda.runtime.events.S3Event;
import com.amazonaws.services.s3.AmazonS3;
import com.amazonaws.services.s3.AmazonS3ClientBuilder;
import com.amazonaws.services.s3.model.S3Object;
import com.fasterxml.jackson.databind.ObjectMapper;
import redis.clients.jedis.Jedis;
import redis.clients.jedis.JedisPool;

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.nio.charset.StandardCharsets;
import java.util.*;

public class ProcessCatalogHandler implements RequestHandler<S3Event, String> {

    private static final AmazonS3 s3Client = AmazonS3ClientBuilder.defaultClient();
    private static final ObjectMapper mapper = new ObjectMapper();
    private static final String REDIS_HOST = System.getenv("REDIS_HOST");
    private static final int REDIS_PORT = Integer.parseInt(System.getenv("REDIS_PORT"));
    private static final JedisPool jedisPool = new JedisPool(REDIS_HOST, REDIS_PORT);

    @Override
    public String handleRequest(S3Event event, Context context) {
        try {
            String bucket = event.getRecords().get(0).getS3().getBucket().getName();
            String key = event.getRecords().get(0).getS3().getObject().getKey();

            context.getLogger().log("Procesando archivo: " + key + " desde bucket: " + bucket);

            S3Object s3Object = s3Client.getObject(bucket, key);

            try (BufferedReader reader = new BufferedReader(new InputStreamReader(s3Object.getObjectContent(), StandardCharsets.UTF_8));
                 Jedis jedis = jedisPool.getResource()) {

                jedis.flushDB();
                String headerLine = reader.readLine();
                if (headerLine == null) throw new IllegalArgumentException("Archivo CSV vacío");

                String[] headers = headerLine.split(",");
                String line;
                int total = 0;
                List<String> keyValues = new ArrayList<>();

                while ((line = reader.readLine()) != null) {
                    String[] values = line.split(",");
                    Map<String, String> record = new LinkedHashMap<>();

                    for (int i = 0; i < headers.length && i < values.length; i++) {
                        record.put(headers[i], values[i]);
                    }

                    String id = record.getOrDefault("id", UUID.randomUUID().toString());
                    keyValues.add("catalog:" + id);
                    keyValues.add(mapper.writeValueAsString(record));

                    if (keyValues.size() >= 1000) {
                        jedis.mset(keyValues.toArray(new String[0]));
                        keyValues.clear();
                    }

                    total++;
                }

                if (!keyValues.isEmpty()) {
                    jedis.mset(keyValues.toArray(new String[0]));
                }

                context.getLogger().log("✅ Catálogo procesado correctamente. Total registros: " + total);
            }

            return "Procesamiento exitoso";
        } catch (Exception e) {
            context.getLogger().log("❌ Error procesando catálogo: " + e.getMessage());
            return "Error: " + e.getMessage();
        }
    }
}
