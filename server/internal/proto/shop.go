package proto

// ShopReceipt.Price is the total originally paid for the entire stack.
type ShopReceipt struct {
	ID    int `json:"id"`
	Price int `json:"price"`
	InvSlot
}
