import { RedisClientType, createClient } from "redis";

let redisClient: RedisClientType | null = null;

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Authorization",
};

export const handler = async (event?: any) => {
  try {
    // 🧩 Manejo del método OPTIONS (preflight)
    if (event?.httpMethod === "OPTIONS") {
      return {
        statusCode: 200,
        headers: corsHeaders,
        body: JSON.stringify({ message: "CORS preflight OK" }),
      };
    }

    const host = process.env.REDIS_HOST;
    const port = Number(process.env.REDIS_PORT) || 6379;

    console.log("🔌 Intentando conectar a Redis...");
    console.log("➡️ Host:", host);
    console.log("➡️ Port:", port);

    if (!host) {
      throw new Error("❌ Variable REDIS_HOST no está definida en el entorno");
    }

    // Reusar conexión si existe
    if (!redisClient) {
      redisClient = createClient({
        socket: {
          host,
          port,
          reconnectStrategy: false,
          connectTimeout: 2000,
        },
      });

      redisClient.on("error", (err) => {
        console.error("🚨 Error del cliente Redis:", err);
      });

      await redisClient.connect();
      console.log("✅ Conexión a Redis establecida correctamente.");
    }

    // 🔍 Buscar todas las claves que empiecen con "catalog:"
    const keys = await redisClient.keys("catalog:*");
    console.log(`🔑 Total de claves encontradas: ${keys.length}`);

    if (keys.length === 0) {
      return {
        statusCode: 404,
        headers: corsHeaders,
        body: JSON.stringify({ message: "No se encontraron catálogos en Redis" }),
      };
    }

    // Obtener todos los registros en paralelo
    const values = await redisClient.mGet(keys);

    // Filtrar valores nulos y convertir a objetos
    const catalog = values
      .filter((v): v is string => v !== null)
      .map((v) => {
        try {
          return JSON.parse(v);
        } catch {
          return null;
        }
      })
      .filter((v) => v !== null);

    console.log(`📦 Registros válidos obtenidos: ${catalog.length}`);

    return {
      statusCode: 200,
      headers: {
        ...corsHeaders,
        "Content-Type": "application/json",
      },
      body: JSON.stringify(catalog),
    };
  } catch (error) {
    console.error("❗ Error al obtener el catálogo:", error);
    return {
      statusCode: 500,
      headers: corsHeaders,
      body: JSON.stringify({
        message: "Error interno al consultar el catálogo",
        error: (error as Error).message,
      }),
    };
  } finally {
    // 🔒 Mantener conexión abierta entre invocaciones (para mejor performance)
    if (redisClient && redisClient.isOpen) {
      console.log("🔒 Manteniendo conexión Redis abierta para futuras invocaciones.");
    }
  }
};
