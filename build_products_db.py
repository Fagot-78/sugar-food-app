import pandas as pd
import sqlite3
import gzip
import os
import time

# --- НАСТРОЙКИ ---
INPUT_FILE = '/mnt/usb/base/en.openfoodfacts.org.products.csv.gz' # Путь к вашему архиву
OUTPUT_DB = '/home/fagot/sugar-food-app/assets/products.db' # Куда сохранить базу
CHUNK_SIZE = 100000 # Читаем по 100 000 строк за раз (чтобы не забить память)

# Колонки, которые нам нужны (должны точно совпадать с заголовками в CSV)
COLUMNS_TO_KEEP = [
    'code', 'product_name', 'brands', 'countries_en',
    'energy-kcal_100g', 'proteins_100g', 'fat_100g', 
    'carbohydrates_100g', 'sugars_100g', 'fiber_100g', 'salt_100g'
]

def build_database():
    print(f"Начинаю обработку файла: {INPUT_FILE}")
    start_time = time.time()
    
    # Убедимся, что папка для базы существует
    os.makedirs(os.path.dirname(OUTPUT_DB), exist_ok=True)
    
    # Подключаемся к SQLite (создаст файл, если его нет)
    conn = sqlite3.connect(OUTPUT_DB)
    cursor = conn.cursor()
    
    # Создаем основную таблицу
    cursor.execute('''
        CREATE TABLE IF NOT EXISTS products (
            code TEXT,
            name TEXT,
            brands TEXT,
            kcal REAL,
            proteins REAL,
            fats REAL,
            carbs REAL,
            sugars REAL,
            fiber REAL,
            salt REAL
        )
    ''')
    
    # Создаем таблицу для полнотекстового поиска (FTS5)
    cursor.execute('''
        CREATE VIRTUAL TABLE IF NOT EXISTS products_fts USING fts5(
            name, 
            brands, 
            content='products', 
            content_rowid='rowid'
        )
    ''')
    
    total_rows = 0
    saved_rows = 0
    
    # Читаем CSV по частям (chunks)
    # sep='\t' - разделитель табуляция, encoding='utf-8' - кодировка, on_bad_lines='skip' - пропускаем битые строки
    try:
        for chunk in pd.read_csv(INPUT_FILE, sep='\t', compression='gzip', 
                                 usecols=lambda x: x in COLUMNS_TO_KEEP, 
                                 chunksize=CHUNK_SIZE, on_bad_lines='skip', 
                                 dtype=str, encoding='utf-8'):
            
            total_rows += len(chunk)
            
            # 1. Заполняем пустые значения нулями/пустыми строками
            chunk = chunk.fillna('')
            
            # 2. Фильтруем: оставляем только те, где есть калории и углеводы
            # (заменяем запятые на точки для корректного перевода в числа)
            chunk['energy-kcal_100g'] = chunk['energy-kcal_100g'].str.replace(',', '.')
            chunk['carbohydrates_100g'] = chunk['carbohydrates_100g'].str.replace(',', '.')
            
            valid_mask = (chunk['energy-kcal_100g'] != '') & (chunk['carbohydrates_100g'] != '')
            chunk = chunk[valid_mask]
            
            # 3. Фильтруем по странам (Россия, Беларусь, Казахстан)
            # Ищем в колонке countries_en упоминание нужных стран (без учета регистра)
            if 'countries_en' in chunk.columns:
                country_mask = chunk['countries_en'].str.lower().str.contains('russia|belarus|kazakhstan', na=False)
                chunk = chunk[country_mask]
            
            if chunk.empty:
                continue

            # 4. Подготавливаем данные для вставки
            # Преобразуем в числа (если не получается - ставим None)
            def safe_float(val):
                try: return float(val) if val else None
                except: return None

            records = []
            for _, row in chunk.iterrows():
                records.append((
                    row.get('code', ''),
                    row.get('product_name', ''),
                    row.get('brands', ''),
                    safe_float(row.get('energy-kcal_100g')),
                    safe_float(row.get('proteins_100g')),
                    safe_float(row.get('fat_100g')),
                    safe_float(row.get('carbohydrates_100g')),
                    safe_float(row.get('sugars_100g')),
                    safe_float(row.get('fiber_100g')),
                    safe_float(row.get('salt_100g'))
                ))
            
            # Вставляем в базу
            cursor.executemany('''
                INSERT INTO products (code, name, brands, kcal, proteins, fats, carbs, sugars, fiber, salt)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ''', records)
            
            # Записываем в FTS (для быстрого поиска)
            # Получаем rowid только что вставленных записей
            last_rowid = cursor.lastrowid
            first_rowid = last_rowid - len(records) + 1
            
            fts_records = []
            for i, rec in enumerate(records):
                # name, brands, rowid
                fts_records.append((rec[1], rec[2], first_rowid + i))
                
            cursor.executemany('INSERT INTO products_fts (name, brands, rowid) VALUES (?, ?, ?)', fts_records)
            
            conn.commit()
            saved_rows += len(records)
            
            print(f"Обработано строк: {total_rows}. Сохранено в базу: {saved_rows}")
            
    except Exception as e:
        print(f"Ошибка при чтении файла: {e}")
    finally:
        conn.close()
        
    time_elapsed = round(time.time() - start_time, 1)
    file_size_mb = round(os.path.getsize(OUTPUT_DB) / (1024 * 1024), 1) if os.path.exists(OUTPUT_DB) else 0
    
    print("="*40)
    print(f"ГОТОВО! Время выполнения: {time_elapsed} сек.")
    print(f"Всего строк в исходнике: {total_rows}")
    print(f"Сохранено продуктов: {saved_rows}")
    print(f"Размер базы данных: {file_size_mb} МБ")
    print(f"Файл базы: {OUTPUT_DB}")

if __name__ == "__main__":
    build_database()