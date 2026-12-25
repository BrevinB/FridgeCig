package co.brevinb.fridgecig.data

import android.content.Context
import androidx.room.Dao
import androidx.room.Database
import androidx.room.Entity
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.PrimaryKey
import androidx.room.Query
import androidx.room.Room
import androidx.room.RoomDatabase
import androidx.room.Update
import androidx.room.migration.Migration
import androidx.sqlite.db.SupportSQLiteDatabase
import co.brevinb.fridgecig.model.BeverageBrand
import co.brevinb.fridgecig.model.DrinkEntry
import co.brevinb.fridgecig.model.DrinkRating
import co.brevinb.fridgecig.model.DrinkType
import co.brevinb.fridgecig.model.SpecialEdition
import kotlinx.coroutines.flow.Flow
import java.time.Instant

/**
 * Enum fields are stored as their iOS raw strings, so an export from either
 * platform reads on the other and an unknown future edition doesn't break a row.
 */
@Entity(tableName = "drink_entries")
data class DrinkEntryEntity(
    @PrimaryKey val id: String,
    val type: String,
    val brand: String,
    val timestampMs: Long,
    val note: String?,
    val specialEdition: String?,
    val customOunces: Double?,
    val rating: Int?,
    val photoFilename: String?,
    val stateCode: String?,
    val createdAtMs: Long,
    val price: Double? = null,
    val placeName: String? = null,
) {
    /** Null if the drink type is unknown (written by a newer build). */
    fun toModel(): DrinkEntry? {
        val drinkType = DrinkType.fromRaw(type) ?: return null
        return DrinkEntry(
            id = id,
            type = drinkType,
            brand = BeverageBrand.fromRaw(brand),
            timestamp = Instant.ofEpochMilli(timestampMs),
            note = note,
            specialEdition = SpecialEdition.fromRaw(specialEdition),
            customOunces = customOunces,
            rating = DrinkRating.fromValue(rating),
            photoFilename = photoFilename,
            stateCode = stateCode,
            price = price,
            placeName = placeName,
            createdAt = Instant.ofEpochMilli(createdAtMs),
        )
    }

    companion object {
        fun from(e: DrinkEntry) = DrinkEntryEntity(
            id = e.id,
            type = e.type.raw,
            brand = e.brand.raw,
            timestampMs = e.timestamp.toEpochMilli(),
            note = e.note,
            specialEdition = e.specialEdition?.raw,
            customOunces = e.customOunces,
            rating = e.rating?.value,
            photoFilename = e.photoFilename,
            stateCode = e.stateCode,
            createdAtMs = e.createdAt.toEpochMilli(),
            price = e.price,
            placeName = e.placeName,
        )
    }
}

@Dao
interface DrinkEntryDao {
    @Query("SELECT * FROM drink_entries ORDER BY timestampMs DESC")
    fun observeAll(): Flow<List<DrinkEntryEntity>>

    @Query("SELECT * FROM drink_entries ORDER BY timestampMs DESC")
    suspend fun getAll(): List<DrinkEntryEntity>

    @Query("SELECT * FROM drink_entries WHERE id = :id")
    suspend fun get(id: String): DrinkEntryEntity?

    @Insert(onConflict = OnConflictStrategy.IGNORE)
    suspend fun insert(entry: DrinkEntryEntity)

    @Insert(onConflict = OnConflictStrategy.IGNORE)
    suspend fun insertAll(entries: List<DrinkEntryEntity>)

    @Update
    suspend fun update(entry: DrinkEntryEntity)

    @Query("DELETE FROM drink_entries WHERE id = :id")
    suspend fun delete(id: String)

    @Query("DELETE FROM drink_entries")
    suspend fun deleteAll()
}

@Database(entities = [DrinkEntryEntity::class], version = 2, exportSchema = true)
abstract class DrinkDatabase : RoomDatabase() {
    abstract fun drinkEntryDao(): DrinkEntryDao

    companion object {
        /** 1.3: price and where-from on each drink. */
        val MIGRATION_1_2 = object : Migration(1, 2) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE drink_entries ADD COLUMN price REAL")
                db.execSQL("ALTER TABLE drink_entries ADD COLUMN placeName TEXT")
            }
        }

        fun create(context: Context): DrinkDatabase =
            Room.databaseBuilder(context, DrinkDatabase::class.java, "fridgecig.db")
                .addMigrations(MIGRATION_1_2)
                .build()
    }
}
